#!/usr/bin/env python3
"""Decode the keyed instruction stream of this Luau virtualizer without executing it.

The VM opcode identity is recovered statically from the loader's class-table and
rolling construction-time cipher. Dynamic operand values require execution-state
keys, so unresolved values are never fabricated.
"""
from __future__ import annotations
import struct
from dataclasses import dataclass
from pathlib import Path
from typing import Any
from luau_vm_deobfuscator import MOD, FormatError, parse_prototype_header


def readu8(b,o): return b[o]
def readu16(b,o):return struct.unpack_from('<H',b,o)[0]
def readu32(b,o):return struct.unpack_from('<I',b,o)[0]

def parse_meta(b:bytes,offset:int,pid:int)->dict:
    o=offset; d={}
    def fields(formats,names):
        nonlocal o
        for name,fmt in zip(names,formats):
            d[name]=struct.unpack_from('<'+fmt,b,o)[0];o+=struct.calcsize('<'+fmt)
    def HT():fields('H'*6,['B7BhKN','dFjxPf','hlVg','roYIJWe','orxf','M02Oi'])
    def A8():fields('B'*6,['_D1T','tH3KBUXb','Cul9Kma','c5mUudu','noNGcRW6','wSh'])
    def Mox():fields('I'*7,['stIe','aWIeecm','YF3','JYeS','h3xmGUR','vAMya9','eXWyOA'])
    def U0():fields('HHHIIHHI',['He4vqJl','IfVgTme','P7v8j_MT','Rlnm','EgWNjX7','YZkDI1','nvFtc9l','_1_G'])
    perm=(pid*117+336)%6
    choices=[(HT,A8,Mox,U0),(Mox,HT,U0,A8),(A8,U0,HT,Mox),(U0,Mox,A8,HT),(HT,U0,Mox,A8),(Mox,A8,HT,U0)]
    for f in choices[perm]: f()
    if o!=offset+68:raise FormatError(f'proto {pid}: metadata size mismatch')
    return d


def decode_instruction_header(buf:bytes, pid:int, h:dict, verbose=False)->dict:
    """Static construction-time VM instruction lifting, including salted opcode table."""
    m=parse_meta(buf,h['metadata_offset'],pid)
    salt=buf[h['salt_offset']:h['salt_offset']+h['salt_size']]
    # Structural metadata and flag widths.
    n=len(buf); num=h['constant_pool_anchor']; block=h['instruction_index_offset']
    op_flags=h['packed_flags']; widths=(1,2,4)
    widths_=[]
    for i in range(4):
        bit=(op_flags>>(2*i))&3
        if bit>=3:raise FormatError(f'proto {pid}: invalid operand width index {bit}')
        widths_.append(widths[bit])
    # Validated checksum for the two-pass metadata-salt hash.
    ws=(m['stIe']+pid*277+len(salt)*281)%MOD
    gw=(m['aWIeecm']+pid*283+len(salt)*293)%MOD
    for i, v in enumerate(salt,1):
        ws=(ws*307+v+i*31)%MOD
        gw=(gw*311+v+i*37)%MOD
    gw=(gw+ws*313)%MOD
    for i in range(len(salt)-1,-1,-1):
        v=salt[i];nrev=len(salt)-i
        ws=(ws*317+v+nrev*43+(gw%251))%MOD
        gw=(gw*331+v+nrev*47+(ws%257))%MOD
    ws=(ws+gw*337+len(salt)*53)%MOD
    gw=(gw+ws*347+len(salt)*59)%MOD
    if (ws,gw)!=tuple(h['salt_checks']):
        raise FormatError(f'proto {pid}: metadata-salt hashes mismatch {ws,gw} vs {h["salt_checks"]}')

    # First class-key whitening happens after reading salt.
    classes={int(k):list(v) for k,v in h['instruction_class_table'].items()}
    phase1=(m['stIe']+ws)%251
    phase2=(m['aWIeecm']+gw)%251
    for cl,v in classes.items():
        for j in range(1,6):
            mask=(phase1*((j+2)*7)+phase2*((j+3)*11)+cl*((j+4)*13)+pid*((j+5)*17))%251
            v[j-1]=(v[j-1]-mask)%251
        if v[2]>15 or v[3]>15 or v[4]>2:
            raise FormatError(f'proto {pid}: invalid instruction class {cl}: {v}')

    end_index=block+h['vm_instruction_count']*16
    origin=end_index
    nav=origin
    x=(m['stIe']+ws+pid*401+m['YF3']*17)%MOD
    y=(m['aWIeecm']+gw+pid*409+m['YF3']*19)%MOD
    # Param #16 is the second byte of the 3-byte prototype header (H at offset 4),
    # but the per-block instruction count is a header byte after the constant-pool anchor.
    rec_end=h['record_start_offset']+h['record_byte_region']
    per_block=buf[rec_end+5] # h['packed_flags'] is rec_end+4
    if per_block<=0: raise FormatError(f'proto {pid}: invalid instructions per block')
    decoded=[]
    for inst_id in range(num):
        group=inst_id//per_block
        d_on=block+group*16
        ky=(ws+(gw*3)%MOD+pid*317+(group+1)*331+((group+1)*(group+8)%251)*337)%MOD
        def d_byte(which):
            dstart=3 if which>=3 else buf[d_on+4+which]
            f=buf[d_on+7]; offset=(m['wSh']+group*73+ws%251+gw%251+m['P7v8j_MT']%251)%251
            mask=(offset+(x%251)*31+(y%251)*37+inst_id*41+(which+1)*f)%251
            return (buf[nav+dstart]-mask)%251
        a=d_byte(0); b=d_byte(1)
        mult=buf[d_on+2]; sub=buf[d_on+3]
        obf_class=((a-b-ky%251-sub)*mult)%251
        record=classes.get(obf_class)
        if record is None:raise FormatError(f'proto {pid}, instruction {inst_id}: opcode lookup miss class={obf_class}')
        check=d_byte(3)
        offset=(m['wSh']+group*73+ws%251+gw%251+m['P7v8j_MT']%251)%251
        vzq=(obf_class*43+b*47+record[0]*53+(ky%251)*59+(x%251)*61+(y%251)*67+offset+inst_id*71)%251
        if check != vzq:
            # In loader, check compares bitwise (check XOR vzq)==0; known correct equality.
            raise FormatError(f'proto {pid}, instruction {inst_id}: opcode tag mismatch {check}!={vzq}')
        is_inst=(record[0]-m['tH3KBUXb'])*m['Cul9Kma']%251
        canonical=(is_inst*117+183)%251
        operand_flags=record[2]; extra=record[4]
        inst_start=nav
        nav+=4+sum(widths_[i] for i in range(4) if (operand_flags>>i)&1)+4+(4 if extra==1 else 8 if extra==2 else 0)
        if nav>len(buf)-183:raise FormatError(f'proto {pid}: instruction overflow at {inst_id}')
        entry={'pc':inst_id,'vm_opcode':canonical,'class_id':obf_class, 'class_data':record.copy(),
               'format_flags':operand_flags,'extra_mode':extra,'file_offset':inst_start,'file_end':nav,
               'operand_data':buf[inst_start+4:nav-4].hex(),
               'group':group,'construction_key':[x,y],'ky':ky}
        decoded.append(entry)
        for pos in range(inst_start,nav):
            v=buf[pos]; j=pos-inst_start+1
            x=(x*m['He4vqJl']+v+j*23+inst_id*29)%MOD
            y=(y*m['IfVgTme']+v+j*31+inst_id*37+(x%251))%MOD
        y=(y+x*41+(nav-inst_start)*43+inst_id*47)%MOD
    if nav!=len(buf)-183:raise FormatError(f'proto {pid}: instruction list stops at {nav}, expected {len(buf)-183}')
    # Final opcode mapping key is made once at end of prototype construction.
    phase3=(m['stIe']+ws*3)%251
    phase4=(m['aWIeecm']+gw*5)%251
    for cl,v in classes.items():
        for j in range(1,6):
            mask=(phase3*((j+1)*7)+phase4*((j+2)*13)+cl*((j+3)*17))%251
            v[j-1]=(v[j-1]+mask)%251
    return {'id':pid,'metadata':m,'metadata_salt':[ws,gw], 'widths':widths_,
            'opcodes':decoded,'raw_header':h,'index_offset':block,'class_table':classes, 'entry_count':num,'entry_offset':origin}

# 16777213 is the prime for signed relative jump encoding.
def decode_operands(buf:bytes, lifted:dict) -> None:
    """Decrypt each VM instruction's three arguments and optional branch delta.

    The loader's `Jjc` state is initialized to zero and has no assignments;
    the remaining key material is stored per-instruction in the header table.
    """
    pid=lifted['id'];m=lifted['metadata'];ws,gw=lifted['metadata_salt']
    widths=lifted['widths']
    for row in lifted['opcodes']:
        pc=row['pc']; start=row['file_offset'];group=row['group'];x,y=row['construction_key']
        ky=row['ky'];a=row['class_data']; flag=row['format_flags']
        # Group descriptors precede the entry_offset and are `block_count * 16` long.
        d_on=lifted['index_offset']+group*16
        f=buf[d_on+7]
        offset=(m['wSh']+group*73+ws%251+gw%251+m['P7v8j_MT']%251)%251
        pos=start+4
        args={}
        def read_operand(label,width,which):
            nonlocal pos
            num=0
            for k in range(width):
                absolute=pos+k
                drpm=absolute-(start+4)+1
                mask=(offset+(x%256)*11+(y%256)*13+pc*17+drpm*f*3+group*19+0*43)%256
                num+=((buf[absolute]-mask)%256)<<(8*k)
            pos+=width
            # Each argument slot has a separate affine obfuscation bit.
            if (a[3]//which)%2:
                num=((num-m['hlVg']-pc*m['roYIJWe']-which*m['orxf']-group*m['M02Oi']-ky%65521)*m['dFjxPf'])%65521
            return num
        order_by_group= ((1,2,4),(2,1,4),(1,4,2),(4,1,2),(2,4,1),(4,2,1))[buf[d_on]] if buf[d_on] < 6 else None
        if order_by_group is None:raise FormatError(f'proto {pid}: invalid operand order byte')
        # The operand-stream order is selected separately for every instruction block.
        for which in order_by_group:
            if flag & which:
                idx={1:0,2:1,4:2}[which]
                args[str(which)]=read_operand('arg'+str(which),widths[idx],which)
        if flag&8:
            absolute=pos;size=widths[3]
            num=0
            for k in range(size):
                drpm=absolute-(start+4)+k+1
                mask=(offset+(x%256)*11+(y%256)*13+pc*17+drpm*f*3+group*19)%256
                num+=((buf[absolute+k]-mask)%256)<<(8*k)
            pos+=size
            num=((num-m['EgWNjX7']-x*m['YZkDI1']-y*m['nvFtc9l'])%16777213)*m['Rlnm']%16777213
            relative=-(num//2)-1 if num&1 else num//2
            args['relative_branch']=relative
        # Skip optional operands: these are separate 32-bit data fields, not byte-code operands.
        if row['extra_mode']>0:
            args['extra_raw_hex']=buf[pos:pos+4*row['extra_mode']].hex()
            pos+=4*row['extra_mode']
        if pos+4!=row['file_end']:
            raise FormatError(f'proto {pid} pc {pc}: operand size did not match instruction envelope')
        tag=readu16(buf,pos)
        expected=(m['P7v8j_MT']+pid*317+pc*331+(((row['vm_opcode']-183)*pow(117,-1,251))%251)*337+
                  args.get('1',0)*347+args.get('2',0)*349+args.get('4',0)*353+
                  ((pc+args['relative_branch'] if 'relative_branch' in args else 4294967295)%65521)*367+(ky%65521)*373)%65521
        # Prototypes use a fixed, non-dynamic checksum for each decoded envelope.
        row['operands']=args
        row['checksum_tag']={'stored':tag,'calculated':expected,'match':(tag==expected)}
        digest=readu16(buf,pos+2)
        base=(m['P7v8j_MT']+ws%65521+gw%65521+pid*257+pc*263+group*269+(pos+2-start)*271)%65521
        for k in range(start,pos+2):base=(base*251+buf[k]+(k-start+1)*17)%65521
        row['bytes_checksum']={'stored':digest,'calculated':base,'match':digest==base}
        if tag!=expected or digest!=base:
            raise FormatError(f'proto {pid} pc {pc}: VM envelope checksum failure (tag={tag}/{expected}, bytes={digest}/{base})')
        if 'relative_branch' in args: row['jump_target']=pc+args['relative_branch']


def decode_constant(buf:bytes, lifted:dict, index:int, pc:int, selector:int):
    """Decrypt and verify a constant record for a particular instruction/selector.

    The per-use key includes the instruction's canonical opcode and offset. A
    failure is ordinary if this selector is not used by this constant reference.
    """
    if index<1:return None
    pid=lifted['id']; h=lifted['raw_header'];m=lifted['metadata'];ws,gw=lifted['metadata_salt']
    if index>len(h['records']) or pc<0 or pc>=len(lifted['opcodes']):return None
    row=lifted['opcodes'][pc]
    rawop=((row['vm_opcode']-183)*pow(117,-1,251))%251
    key=(m['_1_G']+pid*509+pc*521+rawop*523+selector*541)%MOD
    lane_count=len(h['lane_keys']);ln=(index-1)%lane_count;lane=h['lane_keys'][ln]
    rec=h['records'][index-1];pos=rec['byte_offset']
    if buf[pos+1]!=ln:return None
    typ=(buf[pos]-lane['b0']-index*lane['b1']-(key%251))%251
    size=readu32(buf,pos+2)
    if size>100000 or typ not in (0,1,2,3,4,5,6,7):return None
    x=(lane['key']+m['stIe']+ws+((gw*3)%4294967296)+pid*131+index*lane['mul']+(key%4294967296))%4294967296
    a=x&255;b=(x>>8)&255;c=(x>>16)&255
    plain=bytearray()
    for j in range(1,size+1):
        mask=(a+j*(b+1)+((j*(j+3))%251)*(c*2+1))%256
        plain.append((buf[pos+5+j]-mask)%256)
    v=bytes(plain)
    if typ==4:
        try:constant=v.decode('utf8')
        except UnicodeDecodeError: constant=v
    elif typ==7:
        if not v:return None
        fragments={};o=1
        for _ in range(v[0]):
            if o+3>len(v):return None
            k=v[o];width=readu16(v,o+1);o+=3
            if o+width>len(v):return None
            fragments[k]=v[o:o+width];o+=width
        if o!=len(v):return None
        vv=b''.join(fragments.get(i,b'') for i in range(1,len(fragments)+1))
        try:constant=vv.decode('utf8')
        except UnicodeDecodeError:constant=vv
    elif typ==3 and size==8: constant=struct.unpack('<d',v)[0]
    elif typ in (5,6) and size==4:constant=readu32(v,0)*(1 if typ==5 else -1)
    elif typ in (0,1,2) and size==0:constant={0:None,1:False,2:True}[typ]
    else:return None
    # Both integrity hashes use decrypted bytes, plus primitive type metadata.
    check1=(lane['tag']+m['stIe']+ws+(key%MOD)+pid*173+index*181+(len(v)+1)*191)%MOD
    check1=(check1*257+typ+17)%MOD
    for j,b in enumerate(v,1):check1=(check1*257+b+(j+1)*17)%MOD
    check2=(lane['tag']+m['YF3']+(key*3)%MOD+ws+(gw*3)%MOD+pid*347+index*349+(len(v)+1)*353)%MOD
    check2=(check2*359+typ+(len(v)+1)*41)%MOD
    for j,b in enumerate(reversed(v),1):check2=(check2*359+b+j*41)%MOD
    if (check1,check2)!=(readu32(buf,pos+6+size),readu32(buf,pos+10+size)):
        return None
    return {'index':index,'pc':pc,'selector':selector,'kind':typ,'value':constant}


def decode_all_constants(buf:bytes,lifted:dict, selectors=range(0,12))->dict:
    entries={}
    ids=set()
    for op in lifted['opcodes']:
        for name in ['1','2','4']:
            if name in op.get('operands',{}):ids.add(op['operands'][name])
    # Include all record indices for the full constant search: many are dead or
    # referenced indirectly by nested values rather than instruction operands.
    ids.update(range(1,len(lifted['raw_header']['records'])+1))
    # Avoid quadratic explosion: selectors are computed for each instruction. 
    for row in lifted['opcodes']:
        # The selector is a per-use number, not always 1.
        for index in ids:
            if not 1<=index<=len(lifted['raw_header']['records']):continue
            for selector in selectors:
                c=decode_constant(buf,lifted,index,row['pc'],selector)
                if c is not None:
                    entries[(index,row['pc'],selector)] = c
    return entries
