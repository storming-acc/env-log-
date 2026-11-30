#!/usr/bin/env python3
"""Static unpacker/analyzer for the keyed Base85 + LZ + Luau VM family.

This tool NEVER executes input Lua code. It validates two integrity hashes and
unpacks the format to its binary VM container. Unsupported layout variants
are reported, not silently called 'deobfuscated'.
"""
from __future__ import annotations
import argparse, json, re, struct, sys, hashlib
from pathlib import Path

MOD = 2147483647
U32 = 0xFFFFFFFF

class FormatError(Exception): pass

def parse_lua_string(raw: str) -> bytes:
    """Decode the subset of normal Lua quoted literals used by this VM format."""
    assert raw[0] in "\"'" and raw[-1] == raw[0]
    out = bytearray(); i=1
    while i<len(raw)-1:
        c=raw[i]
        if c != '\\':
            out.extend(c.encode('utf8')); i+=1; continue
        i+=1
        if i>=len(raw)-1: raise FormatError('truncated escape')
        e=raw[i];i+=1
        if e in 'abfnrtv': out.append({'a':7,'b':8,'f':12,'n':10,'r':13,'t':9,'v':11}[e])
        elif e.isdigit():
            d=e
            while len(d)<3 and i<len(raw)-1 and raw[i].isdigit(): d+=raw[i];i+=1
            value=int(d)
            if value>255: raise FormatError('invalid Lua decimal escape')
            out.append(value)
        elif e=='z':
            while i<len(raw)-1 and raw[i].isspace():i+=1
        else: out.extend(e.encode('utf8'))
    return bytes(out)

def get_literals(text: str) -> list[dict]:
    out=[];i=0;n=len(text)
    while i<n:
        if text[i] not in '"\'': i+=1;continue
        a=i;c=text[i];i+=1
        while i<n:
            if text[i]=='\\': i+=2
            elif text[i]==c: i+=1;break
            else:i+=1
        if i>n or text[i-1]!=c:raise FormatError(f'unterminated Lua literal at {a}')
        raw=text[a:i]
        out.append({'start':a, 'end':i,'raw':raw,'value':parse_lua_string(raw)})
    return out

def nearby_groups(lits: list[dict], text: str):
    """Find runs of 3 or 4 adjacent long string arguments, by lexer positions."""
    groups=[]
    for i in range(len(lits)):
        for width in (3,4):
            g=lits[i:i+width]
            if len(g)!=width or min(len(v['value']) for v in g)<16:continue
            between=[text[g[k]['end']:g[k+1]['start']].strip() for k in range(width-1)]
            if all(s==',' for s in between):groups.append(g)
    return groups

def get_outer_key(text: str, lits: list[dict]):
    # End of file normally is: end)("<salt>",{}):<entry>()(...)
    salt=lits[-1]['value']
    if lits[-1]['start'] < len(text)*0.90:raise FormatError('missing outer salt')
    m=re.search(r'local\s+(\w+)=(\d+)\s+for\s+\w+=1,#\w+\s+do\s+\1=\(\1\*(\d+)\+string\.byte\(\w+,\w+\)\+\w+\*(\d+)\)%(\d+)\s+end\s+if\s+\1~=(\d+)',text[:500])
    if not m:raise FormatError('outer integrity formula changed')
    seed, multiplier, index_factor,mod,target=map(int,m.groups()[1:]);h=seed
    for ix,b in enumerate(salt,1):h=(h*multiplier+b+ix*index_factor)%mod
    if h!=target:raise FormatError(f'outer hash mismatch ({h} != {target}); possible unsupported Lua escapes or modified payload')
    km=re.search(r'local\s+\w+=\(\w+\+#\w+\*(\d+)\+string\.byte\(\w+,1\)\*(\d+)\)%(\d+)',text[:500])
    if not km:raise FormatError('outer key derivation changed')
    x,y,z=map(int,km.groups())
    return (h+len(salt)*x+salt[0]*y)%z, {'value':h,'length':len(salt),'valid':True}

def decode_symbols(streams: list[bytes], count: int, profile: str, context: str):
    if profile=='main':
        # Matches the three-way interleave: stream[i % 3][i // 3].
        match=re.search(r'\(\(\(\w+-(\d+)-(\d+)-\(\w+\+1\)\*(\d+)-\(\w+\)\*(\d+)\)\*(\d+)\)%85\)',context)
        if not match:raise FormatError('main Base85 whitening parameters not found')
        a,b,c,d,e=map(int,match.groups())
        if len(streams)!=3:raise FormatError('main stream count differs from 3')
        def symbol(i):
            lane=i%3;v=streams[lane][i//3]-35
            if v>=59:v-=3
            return ((v-a-b-(i+1)*c-lane*d)*e)%85
    else:
        match=re.search(r'return\s*\(\(\(\w+-(\d+)-(\d+)-\(\w+\+1\)\*(\d+)-\((\d+)\)\*(\d+)\)\*(\d+)\)%85\)',context)
        if not match:raise FormatError('metadata Base85 whitening parameters not found')
        a,b,c,d,e,f=map(int,match.groups())
        if len(streams)!=4:raise FormatError('metadata stream count differs from 4')
        def symbol(i):
            lane=i%4;pos=(len(streams[lane])-1)-(i//4)
            v=streams[lane][pos]-35
            if v>=59:v-=3
            return ((v-a-b-(i+1)*c-d*e)*f)%85
    return symbol

def seed_params(text: str, outer_key: int):
    q=re.search(r'if\s+not\s+\w+\s+or\s+\w+~=(\d{8,})\s+then',text)
    if not q:raise FormatError('buffer selftest parameters changed')
    q=int(q.group(1))
    m=re.search(r'local\s+\w+=\(\(\w+%4294967296\)\*(\d+)\+(\d+)\)%4294967296\s+local\s+\w+=\(\(\w+%4294967296\)\*(\d+)\+(\d+)\)%4294967296',text)
    if not m:raise FormatError('key-derivation parameters changed')
    a,b,c,d=map(int,m.groups());jk=(q*a+b)&U32;hs=(q*c+d)&U32
    p=re.search(r'local\s+\w+=\w+\(\w+,(\w+\.\w+)\(\1\((\d+),\w+\),\1\(\w+,\w+\)\),(\d+),(\d+),(\d+),(\d+),(\d+)\)',text)
    if not p:raise FormatError('metadata stream params changed')
    main=re.search(r'if\s+\w+==1\s+then\s+return\s+\w+,(\d+),(\d+),(\d+),(\d+),(\d+),(\d+)',text)
    if not main:raise FormatError('main stream params changed')
    k,sz,osz,ch1,ch2,index=map(int,p.groups()[1:])
    k2,sz2,osz2,h1,h2,index2=map(int,main.groups())
    return [{'key':k^jk^hs^outer_key,'packed_size':sz,'original_size':osz,'check1':ch1,'check2':ch2,'index':index},
            {'key':k2^jk^hs,'packed_size':sz2,'original_size':osz2,'check1':h1,'check2':h2,'index':index2}]

def decode_packed(symbol, p: dict) -> bytes:
    key=p['key']&U32;length=p['packed_size']
    out=bytearray();i=0
    mv=key&255;ly=(key>>8)&255;th=(key>>16)&255;rx=(key>>24)&255
    mode=(key>>5)&3
    def mask(offset):
        x=offset+1
        if mode==0:return (mv+x*(ly+1)+((x*(x+3))%251)*(th*2+1)+rx*3)&255
        if mode==1:return (ly+x*(th+3)+((x*(x+7))%251)*(mv*2+1)+rx*5)&255
        if mode==2:return (th+x*(mv+5)+((x*(x+11))%251)*(ly*2+3)+rx*7)&255
        return (rx+x*(ly+7)+((x*(x+13))%251)*(th*2+5)+mv*9)&255
    while len(out)<length:
        n=0
        for j in range(5):
            x=symbol(i);i+=1
            if not 0<=x<=84:raise FormatError(f'Base85 symbol invalid at {i-1}')
            n=n*85+x
        if n>U32:raise FormatError(f'Base85 group overflow at {i-5}')
        for b in ((n>>24)&255,(n>>16)&255,(n>>8)&255,n&255):
            if len(out)>=length:break
            out.append((b-mask(len(out)))&255)
    verify_checksums(out,p)
    return bytes(out)

def verify_checksums(buf: bytes,p: dict) -> None:
    key=p['key']&U32;length=len(buf);idx=p['index']
    r=(key>>7)&3;s=(key>>9)&3;t=(key>>11)&3;u=(key>>13)&3;v=(key>>15)&3
    mult1=(257,263,269,271)[r];mult2=(263,269,271,277)[s]
    add1=(17,23,29,31)[t];add2=(19,31,37,41)[u]
    last=(269,277,281,283)[v]
    h1=(1009+(key%MOD)+(idx+1)*(173+((key>>3)&31))+length*(181+((key>>5)&15)))%MOD
    h2=(2027+(key//251)+(idx+1)*(191+((key>>4)&31))+length*(193+((key>>6)&15)))%MOD
    for i,b in enumerate(buf,1):
        h1=(h1*mult1+b+i*add1)%MOD
        h2=(h2*mult2+b+i*add2)%MOD
    h2=(h2+h1*last)%MOD
    if (h1,h2)!=(p['check1'],p['check2']):
        raise FormatError(f'keyed packed-data hashes invalid: {(h1,h2)} expected {(p["check1"],p["check2"])}')

def decompress_packed(buf: bytes,p: dict) -> bytes:
    size=p['original_size'];key=p['key']&U32
    out=bytearray();cursor=0;bit=8;flags=0
    # From the literal/backreference stream: flag bit 0/1 chooses opcode.
    match_bit=key&1
    mode=(key>>2)%3
    shift=(5,6,7)[mode];width=1<<shift
    while len(out)<size:
        if bit>=8:
            if cursor>=len(buf):raise FormatError('truncated flag byte')
            flags=buf[cursor];cursor+=1;bit=0
        flag=(flags>>bit)&1;bit+=1
        if flag==match_bit:
            if cursor+2>len(buf):raise FormatError('truncated backreference')
            a,b=buf[cursor],buf[cursor+1];cursor+=2
            packed=(a<<8)+b if ((key>>1)&1) else a+(b<<8)
            offset=(packed//width)+1
            length=(packed%width)+3
            if offset>len(out) or len(out)+length>size:raise FormatError('invalid LZ backreference')
            for _ in range(length):out.append(out[-offset])
        else:
            if cursor>=len(buf):raise FormatError('truncated literal')
            out.append(buf[cursor]);cursor+=1
    if cursor!=len(buf):raise FormatError(f'{len(buf)-cursor} trailing packed bytes')
    return bytes(out)

def unpack(text: str):
    literals=get_literals(text)
    groups=nearby_groups(literals,text)
    triples=[g for g in groups if len(g)==3 and sum(map(lambda t:len(t['value']),g))>2000]
    quads=[g for g in groups if len(g)==4 and sum(map(lambda t:len(t['value']),g))>60]
    if len(triples)!=1 or len(quads)!=1:raise FormatError(f'expected 1 large triple and 1 small quadruple (got {len(triples)} / {len(quads)})')
    main_g=triples[0];meta_g=quads[0]
    if meta_g[0]['start']<main_g[-1]['end']:raise FormatError('unexpected stream order')
    outer,integrity=get_outer_key(text,literals)
    pars=seed_params(text,outer)
    outputs=[]
    for title,g,p in [('meta',meta_g,pars[0]),('vm',main_g,pars[1])]:
        sym=decode_symbols([t['value'] for t in g],p['packed_size'],title if title!='vm' else 'main',text[max(0,g[0]['start']-1500):g[0]['start']])
        raw=decode_packed(sym,p)
        decompressed=decompress_packed(raw,p)
        outputs.append(decompressed)
    return outputs,pars,integrity

def parse_manifest(data: bytes):
    """Decode virtual prototype directory: this is not original source code."""
    def check(off,n):
        if off<0 or off+n>len(data):raise FormatError(f'manifest read overflow at {off}')
    def u8(off):check(off,1);return data[off]
    def u16(off):check(off,2);return struct.unpack_from('<H',data,off)[0]
    def u32(off):check(off,4);return struct.unpack_from('<I',data,off)[0]
    n=u32(0);a=u32(4);b=u32(8);mlen=u32(12)
    if n>5000 or 16+mlen>len(data):raise FormatError('invalid manifest header')
    entries=[];pos=16;end=pos+mlen
    for rank in range(1,n+1):
        check(pos,16)
        encoded_id=u16(pos); lane_count=u8(pos+2);order=(u8(pos+3)-(b%3)-((encoded_id-a%65521-rank*17)%65521)-rank)%3
        pos+=4
        if not 1<=lane_count<=4:raise FormatError(f'bad lane count #{rank}')
        values=[u32(pos+i*4) for i in range(3)];pos+=12
        if order==0:sz,chk1,chk2=values
        elif order==1:chk1,chk2,sz=values
        else:chk2,sz,chk1=values
        proto_id=(encoded_id-(a%65521)-rank*17)%65521
        sz=(sz-b-proto_id*131-rank*137)&U32
        chk1=(chk1-a-proto_id*139-rank*149)&U32
        chk2=(chk2-b-proto_id*151-rank*157)&U32
        slices=[]
        for j in range(1,lane_count+1):
            check(pos,10)
            v=(u16(pos)-(a%65521)-proto_id*31-j*17-rank*7)%65521
            part_len=(u32(pos+2)-a-proto_id*163-j*167-rank*173)&U32
            part_src=(u32(pos+6)-b-proto_id*179-j*181-rank*191)&U32
            slices.append({'source':v,'offset':part_len,'length':part_src})
            pos+=10
        entries.append({'id':proto_id,'size':sz,'check1':chk1,'check2':chk2,'slices':slices,'slice_bytes':sum(e['length'] for e in slices)})
    if pos!=end:raise FormatError(f'manifest prototype directory ends at {pos}, expected {end}')
    aliases=u16(pos);pos+=2
    names={}
    for _ in range(aliases):
        key=u8(pos);length=u8(pos+1);pos+=2;check(pos,length)
        names[key]=data[pos:pos+length].decode('utf8','replace');pos+=length
    return {'prototypes':entries,'names':names,'header':{'count':n,'seed_a':a,'seed_b':b,'directory_length':mlen,'length':len(data)}}

def extract_prototypes(manifest: dict, vm: bytes):
    """Reassemble all named function images and verify their independent hashes."""
    h=manifest['header'];seed_a=h['seed_a'];seed_b=h['seed_b']
    results={}
    for entry in manifest['prototypes']:
        proto_id=entry['id']
        if proto_id in results:raise FormatError(f'duplicate prototype {proto_id}')
        chunks=[]
        for part in entry['slices']:
            if part['source']!=1:raise FormatError(f'unsupported stream {part["source"]} in function {proto_id}')
            off,size=part['offset'],part['length']
            if size<0 or off+size>len(vm):raise FormatError(f'prototype {proto_id} out of bounds')
            chunks.append(vm[off:off+size])
        data=b''.join(chunks)
        if len(data)!=entry['size']:raise FormatError(f'prototype {proto_id} length mismatch')
        k1=(seed_a+proto_id)%4;k2=(seed_b+proto_id*3)%4
        k3=(seed_a//32)%4;k4=(seed_b//128)%4;k5=(seed_a+seed_b+proto_id)%4
        mul1=(257,263,269,271)[k1];mul2=(263,269,271,277)[k2]
        q1=(23,29,31,37)[k3];q2=(29,37,41,43)[k4]
        c=(271,277,281,283)[k5]
        a=(seed_a+proto_id*(173+((seed_b//8)%32))+len(data)*(181+((seed_a//16)%16)))%MOD
        b=(seed_b+proto_id*(191+((seed_a//32)%32))+len(data)*(193+((seed_b//64)%16)))%MOD
        for i,v in enumerate(data,1):
            a=(a*mul1+v+i*q1)%MOD
            b=(b*mul2+v+i*q2)%MOD
        b=(b+a*c)%MOD
        if (a,b)!=(entry['check1'],entry['check2']):raise FormatError(f'prototype {proto_id} failed independent hash checks')
        results[proto_id]=data
    return results

def parse_prototype_header(data: bytes,expected_id: int):
    """Decode the static VM prototype layout and instruction envelope index.

    Source statements remain virtualized and dynamically state-keyed.
    """
    p=0
    def read(fmt):
        nonlocal p
        width=struct.calcsize('<'+fmt)
        if p+width>len(data):raise FormatError(f'prototype {expected_id}: truncated at {p}')
        v=struct.unpack_from('<'+fmt,data,p)[0];p+=width;return v
    def advance(length):
        nonlocal p
        if length<0 or p+length>len(data):raise FormatError(f'prototype {expected_id}: invalid skip {length} at {p}')
        at=p;p+=length;return at
    proto_id=read('I')
    if proto_id!=expected_id:raise FormatError(f'function id mismatch {proto_id} vs {expected_id}')
    param_info=read('H'); flags=read('B'); n_seeds=read('H')
    if n_seeds>2000:raise FormatError(f'prototype {proto_id}: seed table too big')
    seeds=[]
    for i in range(1,n_seeds+1):
        a=read('B');b=read('H')
        seeds.append({'slot':(a-183-proto_id*7-i*11)%251,'value':((b-183-proto_id*13-i*17)%65521*61060)%65521})
    n_table=read('H')
    if n_table>10000:raise FormatError(f'prototype {proto_id}: table too big')
    scalars=[]
    for i in range(1,n_table+1):scalars.append(((read('H')-183-proto_id*17-i*19)%65521*61060)%65521)
    n_mapping=read('H')
    if n_mapping>2000:raise FormatError(f'prototype {proto_id}: opcode mapping too large')
    instr_classes={}
    for i in range(1,n_mapping+1):
        vals=[read('B') for _ in range(6)]
        offsets=[proto_id*19+i*17+183,proto_id*23+i*29+117,proto_id*31+i*37+192,proto_id*41+i*43+117,proto_id*47+i*53+183,proto_id*59+i*61+126]
        vals=[(v-o)%251 for v,o in zip(vals,offsets)]
        instr_classes[str(vals[0])]=vals[1:]
    n_lane=read('B')
    if not 1<=n_lane<=50:raise FormatError(f'prototype {proto_id}: invalid lane count')
    lanes=[]
    for _ in range(n_lane):lanes.append({'b0':read('B'),'b1':read('B'),'key':read('I'),'mul':read('H'),'tag':read('I')})
    n_records=read('I');bytes_records=read('I')
    if n_records>200000:raise FormatError(f'prototype {proto_id}: too many encoded records')
    records_start=p;record_desc=[]
    for i in range(1,n_records+1):
        if p+14>len(data):raise FormatError(f'prototype {proto_id}: truncated record')
        length=struct.unpack_from('<I',data,p+2)[0]
        lane=data[p+1]
        if lane!=(i-1)%n_lane:raise FormatError(f'prototype {proto_id}: lane mismatch at record {i}')
        if length>len(data):raise FormatError(f'prototype {proto_id}: bad record length')
        record_desc.append({'index':i,'byte_offset':p,'lane':lane,'payload_length':length})
        advance(14+length)
    if p!=records_start+bytes_records:raise FormatError(f'prototype {proto_id}: record region size mismatch')
    anchor=read('I');packed_flags=read('B');more_flags=read('B');n_instructions=read('H');salt_size=read('I')
    salt_start=advance(salt_size)
    salt_hash1=read('I');salt_hash2=read('I')
    # Four metadata structs are permuted by prototype ID.
    metadata_offset=advance(68)
    instr_offset=p
    advance(n_instructions*16)
    return {'id':proto_id,'size':len(data),'params':param_info,'flags':flags,'seed_table':seeds,'scalar_table':scalars,'instruction_class_table':instr_classes,'lane_keys':lanes,'encoded_record_count':n_records,'records':record_desc,'record_byte_region':bytes_records,'record_start_offset':records_start,'constant_pool_anchor':anchor,'packed_flags':packed_flags,'extra_flags':more_flags,'vm_instruction_count':n_instructions,'instruction_block_count':n_instructions,'actual_instruction_count':anchor,'salt_size':salt_size,'salt_offset':salt_start,'salt_checks':[salt_hash1,salt_hash2],'metadata_offset':metadata_offset,'instruction_index_offset':instr_offset,'encoded_tail_offset':p,'encoded_tail_size':len(data)-p,'decoded_source':False}

def printable_runs(data,minlen=5):
    # Never fabricate source code from these; this is just a binary-strings report.
    return [x.decode('ascii') for x in re.findall(rb'[\x20-\x7e]{'+str(minlen).encode()+rb',}',data)]

def main():
    ap=argparse.ArgumentParser(description='Statically decode the two layers of a keyed Base85/LZ Luau virtualizer, and inspect its VM directory. Never executes input.')
    ap.add_argument('input',type=Path,help='obfuscated Lua file')
    ap.add_argument('-o','--output',type=Path,default=Path('recovered'),help='output directory')
    ap.add_argument('--strict',action='store_true',help='return nonzero unless actual Lua source is reconstructed')
    args=ap.parse_args();args.output.mkdir(parents=True,exist_ok=True)
    try:
        text=args.input.read_text('utf8')
        (meta,vm),pars,outer=unpack(text)
        manifest=parse_manifest(meta)
        blobs=extract_prototypes(manifest,vm)
        structures={str(i):parse_prototype_header(b,i) for i,b in blobs.items()}
        (args.output/'manifest.bin').write_bytes(meta)
        (args.output/'vm_package.bin').write_bytes(vm)
        (args.output/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n','utf8')
        (args.output/'vm_structures.json').write_text(json.dumps(structures,indent=2)+'\n','utf8')
        (args.output/'global_symbols.txt').write_text('\n'.join(f'{k}: {v}' for k,v in sorted(manifest['names'].items(),key=lambda i:int(i[0])))+'\n','utf8')
        out=args.output/'prototypes';out.mkdir(exist_ok=True)
        for idx,data in blobs.items(): (out/f'proto_{idx:03d}.bin').write_bytes(data)
        report={'status':'VM_CONTAINER_RECOVERED_NOT_SOURCE', 'file':str(args.input), 'format':'custom Luau keyed Base85/LZ virtualizer', 'static_only':True, 'verified_outer_hash':outer, 'layers':[{'name':name,'decoded_bytes':len(binary),'sha256':hashlib.sha256(binary).hexdigest(),'keyed_hashes_verified':True} for name,binary in [('manifest',meta),('vm_package',vm)]], 'prototypes':len(manifest['prototypes']), 'prototype_hashes_verified':len(blobs), 'virtual_instructions':sum(x['actual_instruction_count'] for x in structures.values()),'global_name_count':len(manifest['names']), 'original_lua_recovered':False, 'limitations':'Container decoder only. For instruction semantics, constants, and control-flow graphs use luau_vm_fuller.py. This stage is not original Lua source.'}
        (args.output/'report.json').write_text(json.dumps(report,indent=2)+'\n','utf8')
        print('Verified and decoded:',len(meta),'manifest bytes,',len(vm),'VM package bytes')
        print('Verified, reassembled prototype binaries:',len(blobs),'entries')
        print('Indexed VM instructions:',report['virtual_instructions'])
        print('Recovered global references:',', '.join(sorted(manifest['names'].values())))
        print('Output:',args.output.resolve())
        print('STATUS: binary VM container recovered; original source NOT recovered')
        return 3 if args.strict else 0
    except (FormatError,ValueError,IndexError,struct.error) as e:
        print('Unsupported or tampered sample:',e,file=sys.stderr)
        return 2

if __name__=='__main__':sys.exit(main())
