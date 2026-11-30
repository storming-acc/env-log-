#!/usr/bin/env python3
"""Offline Arcway 2026 decoder and conservative Lua 5.1 source recovery.

Usage: py arcway_deobf.py obfuscated.lua
Writes ONLY deobfuscated.lua. Never evaluates or executes input Lua.

Important: recognizes the verified Arcway container/guard layout; complex payloads
which cannot be correctly rendered are rejected rather than faked.
"""
from __future__ import annotations
import argparse
import ast
import re
import struct
import sys
import zlib
from pathlib import Path

class Unsupported(Exception): pass

STR = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'')

def matching(s, pos, op='{', cl='}'):
    if s[pos] != op: raise Unsupported('Malformed container')
    level, i = 0, pos
    while i < len(s):
        ch=s[i]
        if ch in ('"', "'"):
            quote=ch; i+=1
            while i < len(s):
                if s[i]=='\\': i+=2; continue
                if s[i]==quote: break
                i+=1
        elif ch==op: level+=1
        elif ch==cl:
            level-=1
            if not level: return i
        i+=1
    raise Unsupported('Unbalanced container')

def split(s):
    pieces=[]; begin=0; stack=[]; pairs={')':'(',']':'[','}':'{'};i=0
    while i<len(s):
        ch=s[i]
        if ch in ('"',"'"):
            quote=ch;i+=1
            while i<len(s):
                if s[i]=='\\': i+=2;continue
                if s[i]==quote:break
                i+=1
        elif ch in '({[':stack.append(ch)
        elif ch in ')}]':
            if not stack or stack[-1]!=pairs[ch]:raise Unsupported('Malformed table expression')
            stack.pop()
        elif ch==',' and not stack:
            pieces.append(s[begin:i]);begin=i+1
        i+=1
    pieces.append(s[begin:]);return [x.strip() for x in pieces if x.strip()]

def lua_string(t):
    out=[];i=1
    while i<len(t)-1:
        c=t[i]
        if c=='\\':
            i+=1;c=t[i]
            if c.isdigit():
                m=re.match(r'\d{1,3}',t[i:]);out.append(chr(int(m.group())));i+=len(m.group());continue
            if c=='x':out.append(chr(int(t[i+1:i+3],16)));i+=3;continue
            out.append({'a':'\a','b':'\b','f':'\f','n':'\n','r':'\r','t':'\t','v':'\v'}.get(c,c))
        else:out.append(c)
        i+=1
    return ''.join(out)

def evaluate(v):
    v=v.strip()
    if '"' in v or "'" in v:
        # Strings separated solely by Lua concatenation operators.
        literals=STR.findall(v)
        if re.sub(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'','X',v).replace('..','').replace('X','').strip():
            raise Unsupported('Unrecognized encoded string expression')
        return ''.join(lua_string(t) for t in literals)
    if not re.fullmatch(r'[0-9a-fA-FxX +\-*/%().]+',v):raise Unsupported('Nonconstant numeric expression')
    def ev(node):
        if isinstance(node,ast.Constant) and type(node.value) in (int,float):return node.value
        if isinstance(node,ast.UnaryOp) and type(node.op) in (ast.USub,ast.UAdd):return -ev(node.operand) if isinstance(node.op,ast.USub) else ev(node.operand)
        if isinstance(node,ast.BinOp):
            a,b=ev(node.left),ev(node.right)
            if isinstance(node.op,ast.Add):return a+b
            if isinstance(node.op,ast.Sub):return a-b
            if isinstance(node.op,ast.Mult):return a*b
            if isinstance(node.op,ast.Div):return a/b
            if isinstance(node.op,ast.Mod):return a%b
        raise Unsupported('Unsupported constant math')
    return ev(ast.parse(v.replace('0X','0x'),mode='eval').body)

def pull_array(expr):
    if not expr.startswith('{') or not expr.endswith('}'):
        raise Unsupported('Expected literal array')
    values=[]
    for item in split(expr[1:-1]):
        if not re.match(r'\[\s*\d+\s*\]\s*=',item):raise Unsupported('Unexpected array entry')
        values.append(evaluate(item.split('=',1)[1]))
    return values

def locate_payload(text):
    # Structural, not sample-specific variable names.
    m=re.search(r'local\s+\w+\s*=\s*\(function\(\)\s*return\s*(\{\s*\{)',text)
    if not m:raise Unsupported('Unsupported Arcway block table format')
    at=m.start(1);end=matching(text,at)
    arr=split(text[at+1:end]);records=[]
    for item in arr:
        if not item.startswith('{') or not item.endswith('}'):raise Unsupported('Nonliteral Arcway record')
        obj={}
        for field in split(item[1:-1]):
            if '=' not in field:raise Unsupported('Unknown Arcway record')
            k,v=field.split('=',1);obj[k.strip()]=evaluate(v)
        records.append(obj)
    if not (1<=len(records)<=20000):raise Unsupported('Invalid block count')
    return records

def decode_blocks(records):
    # Field order is stable for this Arcway variant; names may be randomized.
    keys=list(records[0]); req=('ritoyotoremoseko','shisuraseshine','tsukikusokimi','makohekekumiyomi','kematanetsu','hitsuhesohakota','somifutamaki')
    if all(k in keys for k in req):mapping={k:k for k in req}
    else:
        # Positional fallback only when the serialized table has the exact expected layout.
        if keys[:6]!=list(records[0])[:6] or len(records[0])!=7:raise Unsupported('Unknown block field layout')
        mapping=dict(zip(req,keys[:7]))
    pieces={};total=0
    for n,r in enumerate(records):
        key=lambda k:r[mapping[k]]
        method=int(r.get(mapping['somifutamaki'],1));alphabet=key('kematanetsu');raw=key('hitsuhesohakota')
        if len(raw)%2 or not alphabet or len(alphabet)>256:raise Unsupported('Invalid Arcway alphabet/data')
        lookup={c:i for i,c in enumerate(alphabet)}
        dest=bytearray();ck=0
        for i in range(0,len(raw),2):
            if method==3:
                a=(ord(raw[i])-ord(alphabet[0]))%len(alphabet)
                b=(ord(raw[i+1])-ord(alphabet[0]))%len(alphabet)
            else:
                a=lookup.get(raw[i],0);b=lookup.get(raw[i+1],0)
            v=((a*len(alphabet)+b)%256-int(key('shisuraseshine'))-(len(dest)%int(key('tsukikusokimi'))))%256
            dest.append(v);ck=(ck+v*(len(dest)+11))%2147483647
        if ck!=int(key('makohekekumiyomi')):raise Unsupported(f'Corrupt block {n+1} (checksum)')
        idx=int(key('ritoyotoremoseko'))
        if idx<1 or idx>len(records) or idx in pieces:raise Unsupported('Invalid chunk order')
        pieces[idx]=bytes(dest);total+=len(dest)
        if total>100_000_000:raise Unsupported('Container exceeds safe size limit')
    return b''.join(pieces[k] for k in range(1,len(records)+1))

def decode_key(text):
    # The 94-character affine-pair key encoding lives before its permutation function.
    matches=list(re.finditer(r'local\s+\w+\s*=\s*\(function\([^)]*\)\s*local\s+\w+\s*=\s*("(?:\\.|[^"\\])*"(?:\s*\.\.\s*"(?:\\.|[^"\\])*")*)\s+local',text))
    for m in matches:
        frag=text[m.start():m.start()+4000]
        if '251 end if ' not in frag or '*bl+' not in frag:continue
        src=evaluate(m.group(1))
        if len(src)%2:continue
        key=bytes((((ord(src[i])-33)%94*94+(ord(src[i+1])-33)%94)%256+109)%256 for i in range(0,len(src),2))
        expected=re.search(r'if\s+\w+\s*~=\s*(\([^)]*\)|0[xX][0-9A-Fa-f]+|\d+)\s+then\s+return\s+""',frag)
        if expected and key and sum(x*(i+8) for i,x in enumerate(key))%251==int(evaluate(expected.group(1))):return key
    raise Unsupported('Arcway key format not recognized')

def permutation_recover(encoded,key):
    if not re.fullmatch(rb'[0-9A-Fa-f]+',encoded) or len(encoded)%2:raise Unsupported('Expected hex-encoded Arcway payload')
    buf=bytes.fromhex(encoded.decode('ascii'));n=len(buf)
    perm=list(range(n));rng=sum((i+1)*b for i,b in enumerate(key))%2147483647
    for j in range(n-1,0,-1):
        rng=(rng*1664525+1013904223)%2147483647
        x=rng%(j+1);perm[j],perm[x]=perm[x],perm[j]
    unpermuted=bytearray(n)
    for j,v in enumerate(buf):unpermuted[perm[j]]=(v-key[j%len(key)]*7-(j+1)*3)%256
    return bytes((v-key[j%len(key)]*3-(j+1)*17-(key[j%len(key)]%7)*(j+1))%256 for j,v in enumerate(unpermuted))

def decode_dictionary(text):
    matches=list(re.finditer(r'local\s+\w+\s*=\s*\(function\(\)\s*return\s*(\{\s*\(function\(\))',text))
    candidates=[]
    for m in matches:
        a=m.start(1);b=matching(text,a);items=split(text[a+1:b])
        if all(i.startswith('(function()') for i in items):candidates.append(items)
    if not candidates:raise Unsupported('Unknown Arcway dictionary block')
    parts=max(candidates,key=len);dictionary=[b'']
    if len(parts)>253:raise Unsupported('Too many dictionary entries')
    for idx,part in enumerate(parts):
        arrays=[]
        for m2 in re.finditer(r'local\s+\w+\s*=\s*\{\s*\[1\]',part):
            p=part.index('{',m2.start());q=matching(part,p);arrays.append(part[p:q+1])
        if len(arrays)<2:raise Unsupported('Dictionary shift table missing')
        src=pull_array(arrays[0]);offsets=pull_array(arrays[1]);
        if len(src)!=len(offsets):raise Unsupported('Dictionary shift mismatch')
        transformed=''.join(chr(33+(ord(ch)-33-int(offsets[i]))%94) for i,item in enumerate(src) for ch in item)
        m3=re.search(r'-33-\(+(.+?)\+\w+\*37\)%94\)%94',part)
        if not m3:raise Unsupported('Unknown dictionary affine transform')
        off=m3.group(1)
        while off.count(')')>off.count('('):off=off[:-1]
        bias=int(evaluate(off))
        transformed=''.join(chr(33+(ord(ch)-33-(bias+(i+1)*37)%94)%94) for i,ch in enumerate(transformed))
        tokens=STR.findall(part)
        if not tokens:raise Unsupported('Missing dictionary alphabet')
        alphabet=lua_string(tokens[-1]);places={c:i for i,c in enumerate(alphabet)}
        if len(transformed)%2 or not alphabet:raise Unsupported('Bad dictionary encoding')
        dictionary.append(bytes((places.get(transformed[i],0)*len(alphabet)+places.get(transformed[i+1],0))%256 for i in range(0,len(transformed),2)))
    return dictionary

def decompress(content,dictionary):
    output=bytearray();i=0
    while i<len(content):
        tag=content[i];i+=1
        if tag:output.append(tag)
        else:
            if i>=len(content):raise Unsupported('Truncated compressed stream')
            opcode=content[i];i+=1
            if opcode==0:output.append(0)
            elif opcode==254:
                if i+2>len(content):raise Unsupported('Truncated backreference')
                dist,count=content[i:i+2];i+=2;pos=len(output)-dist
                if pos<0:raise Unsupported('Invalid backreference')
                for x in range(count):output.append(output[pos+x] if pos+x<len(output) else 0)
            elif 0<opcode<len(dictionary):output.extend(dictionary[opcode])
            else:raise Unsupported('Invalid compression token')
        if len(output)>100_000_000:raise Unsupported('Decompressed payload too large')
    return bytes(output)

OPS='MOVE LOADK LOADBOOL LOADNIL GETUPVAL GETGLOBAL GETTABLE SETGLOBAL SETUPVAL SETTABLE NEWTABLE SELF ADD SUB MUL DIV MOD POW UNM NOT LEN CONCAT JMP EQ LT LE TEST TESTSET CALL TAILCALL RETURN FORLOOP FORPREP TFORLOOP SETLIST CLOSE CLOSURE VARARG'.split()

class ChunkReader:
    def __init__(self,buffer):self.b=buffer;self.p=12
    def take(self,n):
        if n<0 or n>50_000_000 or self.p+n>len(self.b):raise Unsupported('Malformed Lua bytecode')
        result=self.b[self.p:self.p+n];self.p+=n;return result
    def num(self,n=4):return int.from_bytes(self.take(n),'little')
    def string(self):
        ln=self.num(8)
        if ln>10_000_000:raise Unsupported('Bytecode string too large')
        v=self.take(ln)
        if ln and v[-1:]!=b'\x00':raise Unsupported('Malformed Lua string constant')
        return v[:-1].decode('utf-8','surrogateescape') if ln else None
    def proto(self,depth=0):
        if depth>100:raise Unsupported('Nested prototype depth exceeded')
        self.string();self.num();self.num();nup=self.num(1);argc=self.num(1);varargs=self.num(1);stack=self.num(1)
        ncode=self.num()
        if ncode>1_000_000:raise Unsupported('Excessive instruction count')
        code=[self.num() for _ in range(ncode)];nc=self.num();constants=[]
        if nc>1_000_000:raise Unsupported('Excessive constant count')
        for _ in range(nc):
            tag=self.num(1)
            if tag==0:constants.append(None)
            elif tag==1:constants.append(self.num(1)!=0)
            elif tag==3:constants.append(struct.unpack('<d',self.take(8))[0])
            elif tag==4:constants.append(self.string())
            else:raise Unsupported('Unsupported bytecode constant type '+str(tag))
        nchild=self.num()
        if nchild>100_000:raise Unsupported('Too many nested prototypes')
        children=[self.proto(depth+1) for _ in range(nchild)]
        for _ in range(self.num()):self.num()   # debug line numbers
        for _ in range(self.num()):self.string();self.num();self.num()  # locals
        for _ in range(self.num()):self.string()  # upvalue names
        return dict(code=code,k=constants,children=children,argc=argc,varargs=varargs,stack=stack,nup=nup)

def unpack_ins(w):
    op=w&63
    if op>=len(OPS):raise Unsupported('Unknown VM opcode '+str(op))
    return dict(op=OPS[op],a=(w>>6)&255,b=(w>>23)&511,c=(w>>14)&511,bx=(w>>14)&262143,sbx=((w>>14)&262143)-131071)

def parse_chunk(buffer):
    if buffer[:12]!=b'\x1bLuaQ\x00\x01\x04\x08\x04\x08\x00':raise Unsupported('Not Lua 5.1 LE double bytecode')
    r=ChunkReader(buffer);root=r.proto()
    if r.p!=len(buffer):raise Unsupported('Trailing bytes in recovered bytecode')
    return root

def protection_prefix(root):
    """Identify only the known Arcway 2026 guard preamble, never general calls."""
    code=[unpack_ins(w) for w in root['code']]
    k=root['k']
    # Arcway's injected scheduler diagnostic and guard call pattern.
    if not (len(code)>20 and 'scheduler probe' in k and 'error' in k and 'pcall' in k):return 0
    # Anchor: CALL guardCheck; TEST; JMP; MOVE err; CALL err.
    for i in range(len(code)-4):
        seq=[x['op'] for x in code[i:i+5]]
        if seq==['CALL','TEST','JMP','MOVE','CALL'] and code[i+1]['c']==1 and code[i+2]['sbx']==2 and code[i+3]['b']==3:
            return i+5
    return 0

def quote(value):
    if value is None:return 'nil'
    if value is True:return 'true'
    if value is False:return 'false'
    if isinstance(value,(int,float)):
        return str(int(value)) if int(value)==value else repr(value)
    if isinstance(value,str):
        # Generate an ASCII-safe Lua source string, including binary constants.
        content=value.encode('utf-8','surrogateescape');out='"'
        for c in content:
            if c==34:out+='\\"'
            elif c==92:out+='\\\\'
            elif c==10:out+='\\n'
            elif c==13:out+='\\r'
            elif c==9:out+='\\t'
            elif 32<=c<127:out+=chr(c)
            else:out+='\\%03d'%c
        return out+'"'
    raise Unsupported('Unsupported constant type')

def indexing(obj,key):
    if isinstance(key,str) and re.fullmatch(r'[A-Za-z_][A-Za-z_0-9]*',key) and key not in ('end','repeat','until','local','if','then','else','do','function','return'):
        return obj+'.'+key
    return obj+'['+quote(key)+']'

def recover_linear(proto,start):
    """Recover straight-line Lua 5.1 statements; reject unstructured constructs."""
    reg={};output=[];ins=[unpack_ins(w) for w in proto['code']];const=proto['k'];called=[]
    def get(r):return reg.get(r,'r'+str(r))
    def rk(n):return quote(const[n&255]) if n&256 else get(n)
    def constv(n):
        if n>=len(const):raise Unsupported('Invalid Lua constant index')
        return const[n]
    def put(r,e):reg[r]=e
    for pc in range(start,len(ins)):
        x=ins[pc];op=x['op'];a=x['a'];b=x['b'];c=x['c']
        if op=='MOVE':put(a,get(b))
        elif op=='LOADK':put(a,quote(constv(x['bx'])))
        elif op=='LOADBOOL':
            if c:raise Unsupported('Conditional LOADBOOL in user program')
            put(a,'true' if b else 'false')
        elif op=='LOADNIL':
            for j in range(a,b+1):put(j,'nil')
        elif op=='GETGLOBAL':
            val=constv(x['bx'])
            if not isinstance(val,str):raise Unsupported('Non-string global name')
            put(a,val if re.fullmatch('[A-Za-z_][A-Za-z_0-9]*',val) else '_G['+quote(val)+']')
        elif op=='GETTABLE':
            key=constv(c&255) if c&256 else None
            put(a,indexing(get(b),key) if c&256 else get(b)+'['+get(c)+']')
        elif op=='SETGLOBAL':
            val=constv(x['bx']);output.append(indexing('_G',val)+' = '+get(a))
        elif op=='SETTABLE':
            dst=indexing(get(a),constv(b&255)) if b&256 else get(a)+'['+get(b)+']'
            output.append(dst+' = '+rk(c))
        elif op=='NEWTABLE':put(a,'{}')
        elif op=='SELF':
            key=constv(c&255) if c&256 else None
            put(a+1,get(b));put(a,indexing(get(b),key) if c&256 else get(b)+'['+get(c)+']')
        elif op in ('ADD','SUB','MUL','DIV','MOD','POW'):
            symbol=dict(ADD='+',SUB='-',MUL='*',DIV='/',MOD='%',POW='^')[op]
            put(a,'('+rk(b)+' '+symbol+' '+rk(c)+')')
        elif op in ('UNM','NOT','LEN'):
            put(a,dict(UNM='-',NOT='not ',LEN='#')[op]+'('+get(b)+')')
        elif op=='CONCAT':put(a,'('+' .. '.join(get(i) for i in range(b,c+1))+')')
        elif op=='CALL':
            if b==0 or c==0:raise Unsupported('Variable-arity function call needs full data flow')
            statement=get(a)+'('+', '.join(get(i) for i in range(a+1,a+b))+')'
            if c==1:output.append(statement)
            elif c==2:put(a,statement)
            else:raise Unsupported('Multi-result CALL needs full data flow')
        elif op=='RETURN':
            if b==0:raise Unsupported('Variable-arity RETURN needs full data flow')
            if b>1:output.append('return '+', '.join(get(i) for i in range(a,a+b-1)))
            # no explicit 'return' in void chunks
        elif op=='JMP':
            if x['sbx']:raise Unsupported('Branching user code requires full control-flow decompilation')
        else:
            raise Unsupported(f'Unsupported user opcode {op} at instruction {pc+1}')
    return '\n'.join(output)+'\n'

def find_affine_shift(source):
    # Identify the transform by its exact byte/index/key arithmetic instead of
    # assuming a numeric key that may change between Arcway builds.
    found=[]
    for m in re.finditer(r'local\s+function\s+(\w+)\((\w+),\s*(\w+)\)',source):
        body=source[m.end():m.end()+1600]
        if re.search(r'\*\s*37',body) and re.search(r'%\s*251',body) and 'string.char' in body and 'table.concat' in body:
            found.append(m.group(1))
    for name in found:
        for call in re.finditer(r'\b'+re.escape(name)+r'\s*\(',source):
            if source[max(0,call.start()-12):call.start()].rstrip().endswith('function'):continue
            at=source.index('(',call.start());end=matching(source,at,'(',')')
            params=split(source[at+1:end])
            if len(params)!=2:continue
            try:
                value=int(evaluate(params[1]))
                if 0<=value<=255:return value
            except (Unsupported,ValueError,SyntaxError):pass
    raise Unsupported('Unrecognized keyed byte transformation')

def deobfuscate(source):
    encoded=decode_blocks(locate_payload(source))
    key=decode_key(source)
    stage=permutation_recover(encoded,key)
    # This Arcway profile uses a fixed affine shift; verify final Adler checksum.
    affine=find_affine_shift(source)
    stage=bytes((value-affine-(((i+1)*37+affine)%251))%256 for i,value in enumerate(stage))
    blob=decompress(stage,decode_dictionary(source))
    m=re.search(r'if\s+\w+\(\w+\)\s*~=\s*(\d{6,12})\s+then\s+error',source)
    if m and zlib.adler32(blob)!=int(m.group(1)):
        raise Unsupported('Final Lua bytecode integrity check failed')
    root=parse_chunk(blob)
    stripped=protection_prefix(root)
    if not stripped:raise Unsupported('Unrecognized guard layout; refusing to silently discard code')
    result=recover_linear(root,stripped)
    if not result.strip():raise Unsupported('No verifiable user statements found')
    return result

def main():
    p=argparse.ArgumentParser(description='Arcway protected Lua to clean source; writes only deobfuscated.lua')
    p.add_argument('input',help='Arcway-obfuscated Lua file');args=p.parse_args()
    try:
        result=deobfuscate(Path(args.input).read_text(encoding='utf-8-sig'))
        target=Path('deobfuscated.lua')
        target.write_text(result,encoding='utf-8')
    except (Unsupported,ValueError,IndexError,KeyError,SyntaxError,UnicodeError,ZeroDivisionError,OverflowError) as exc:
        print('Recovery failed: '+str(exc),file=sys.stderr);return 1
    print('deobfuscated.lua');return 0

if __name__=='__main__':sys.exit(main())
