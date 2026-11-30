const fs = require('fs');
const path = require('path');

const U32 = x => x >>> 0;
const xor = (a, b) => (a ^ b) >>> 0;
const step = x => { x = xor(x, x << 13); x = xor(x, x >>> 17); return xor(x, x << 5); };

function tableAt(src, start) {
  const brace = src.indexOf('{', start);
  if (brace < 0) throw Error('table missing');
  let i = brace + 1, depth = 1, vals = [], quoted = null, value = '';
  while (i < src.length && depth) {
    const c = src[i++];
    if (quoted) {
      if (c === '\\') {
        const e = src[i++];
        if (e === 'n') value += '\n';
        else if (e === 'r') value += '\r';
        else if (e === 't') value += '\t';
        else if (e === '0') value += '\0';
        else if (e === '\n') value += '\n';
        else if (/\d/.test(e)) { let n=e; while (n.length<3 && /\d/.test(src[i]||'')) n+=src[i++]; value+=String.fromCharCode(Number(n)); }
        else value += e;
      } else if (c === quoted) { vals.push(value); value = ''; quoted = null; }
      else value += c;
      continue;
    }
    if (c === '"' || c === "'") { quoted = c; continue; }
    if (c === '{') depth++;
    if (c === '}') depth--;
  }
  if (depth) throw Error('unclosed table');
  return { values: vals, end: i };
}

function findBadvm(src) {
  const expr = [
    /\(\s*(\{\s*\{\s*["']BADVM!)/g,
    /\blocal\s+\w+\s*=\s*(\{\s*["']BADVM!)/g,
    /\(\s*(\{\s*["']BADVM!)/g
  ];
  for (const pattern of expr) {
    let m;
    while ((m = pattern.exec(src))) {
      const brace = src.indexOf('{', m.index);
      const obj = tableAt(src, brace);
      if (!obj.values[0]?.startsWith('BADVM!')) continue;
      const tail = src.slice(obj.end);
      const inline = /^\s*,\s*(0[xX][0-9a-fA-F_]+|0[bB][01_]+|\d[\d_]*)\s*\)/.exec(tail);
      const after = /^\s*;?\s*local\s+\w+\s*=\s*(0[xX][0-9a-fA-F_]+|0[bB][01_]+|\d[\d_]*)/.exec(tail);
      const inside = /,\s*(0[xX][0-9a-fA-F_]+|0[bB][01_]+|\d[\d_]*)\s*}\s*$/.exec(src.slice(brace,obj.end));
      const raw = inline?.[1] || after?.[1] || inside?.[1];
      if (raw) return {blocks:obj.values,seed:Number(raw.replaceAll('_',''))>>>0};
    }
  }
  return null;
}

function unpackBadvm(blocks, seed) {
  let oldY=seed >>> 0;
  oldY=step(oldY);
  let y=oldY || 0x9e3779b9;
  oldY=step(oldY);
  let t=oldY || 0x85ebca6b;
  oldY=step(oldY);
  const radix=85 + oldY%8;
  const charset = [];
  for (let c=33;c<=126;c++) if (c!==34 && c!==92) charset.push(c);
  for (let i=charset.length;i>=2;i--) {
    t=step(t);
    const j=t%i;
    [charset[i-1],charset[j]]=[charset[j],charset[i-1]];
  }
  const lookup=new Map(charset.slice(0,radix).map((x,i)=>[x,i]));
  const chunks=[];
  for(let i=0;i<blocks.length;i++) {
    const block=blocks[i], offset=i===0?6:0, data=block.slice(offset);
    if((i===0 && !block.startsWith('BADVM!')) || !data.length || data.length>2040 || data.length%5 || (i<blocks.length-1 && data.length!==2040)) throw Error('bad encoding block');
    for(let j=0;j<data.length;j+=5) {
      let v=0;
      for(let k=0;k<5;k++) {
        const digit=lookup.get(data.charCodeAt(j+k));
        if(digit===undefined) throw Error(`invalid alphabet at block ${i+1}, offset ${j+k}`);
        v=v*radix+digit;
      }
      if(v>0xffffffff) throw Error('out-of-range base value');
      y=step(y);
      v=xor(v,y);
      chunks.push((v>>>24)&255,(v>>>16)&255,(v>>>8)&255,v&255);
    }
  }
  return Buffer.from(chunks);
}

function parseHeader(bytes) {
  if(bytes.subarray(0,6).toString('ascii')!=='BADVM!') throw Error('decoded header signature mismatch');
  const version=bytes[6], mode=bytes[7], format=bytes.readUInt16LE(8), headerBytes=bytes.readUInt16LE(10);
  if(version!==1 || (mode!==0 && mode!==1) || headerBytes!==28 || format!==7) throw Error('unsupported BADVM header');
  return { mode, unpacked: bytes.readUInt32LE(12), stored:bytes.readUInt32LE(16), crcStored:bytes.readUInt32LE(24), crcClear:bytes.readUInt32LE(20) };
}

function restoreBadvm(bytes) {
  const hdr=parseHeader(bytes);
  if(hdr.unpacked>64*1024*1024 || hdr.stored>64*1024*1024 || 28+hdr.stored>bytes.length) throw Error('bad payload length');
  let at=28, remaining=hdr.stored;
  let k=3235823838, s=3134983649;
  const out=Buffer.alloc(hdr.unpacked);
  let n=0;
  const next=()=>{
    if(!remaining) return null;
    const b=bytes[at++];
    remaining--;
    k=xor(k,b); k=xor(k,k<<5); k=xor(k,k>>>7);
    k=U32(k+0x9e3779b9);
    return b;
  };
  const emit=b=>{
    if(b===null || n>=out.length) throw Error('bad decompression output length');
    out[n++]=b;
    s=xor(s,b); s=xor(s,s<<5); s=xor(s,s>>>7);
    s=U32(s+0x9e3779b9);
  };
  if(!hdr.mode){
    if(hdr.stored!==hdr.unpacked) throw Error('raw payload length mismatch');
    while(remaining) emit(next());
  } else {
    while(remaining){
      const flags=next();
      for(let bit=0;bit<8 && remaining;bit++){
        const b=next();
        if(flags & (1<<bit)) emit(b);
        else {
          const c=next();
          if(c===null) throw Error('truncated backreference');
          const distance=(b|((c&15)<<8))+1, run=(c>>>4)+3;
          if(distance>n) throw Error('invalid backreference distance');
          for(let i=0;i<run;i++) emit(out[n-distance]);
        }
      }
    }
  }
  if(n!==hdr.unpacked || k!==hdr.crcStored || s!==hdr.crcClear) throw Error('decompression checksum mismatch');
  for(let i=28+hdr.stored;i<bytes.length;i++) if(bytes[i]) throw Error('nonzero padding');
  return out;
}

const abc='0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!#$%&()*+-;<=>?@^_`{|}~';

function unpack85(str,len) {
  if(str.length!==Math.ceil(len/4)*5) throw Error('base85 length mismatch');
  const b=Buffer.alloc(Math.ceil(len/4)*4);
  for(let i=0;i<str.length;i+=5){
    let n=0;
    for(let j=0;j<5;j++){
      const k=abc.indexOf(str[i+j]);
      if(k<0) throw Error('bad base85 digit');
      n=n*85+k;
    }
    if(n>0xffffffff) throw Error('base85 overflow');
    b.writeUInt32BE(n>>>0,Math.floor(i/5)*4);
  }
  return b.subarray(0,len);
}

function typedData(buffer) {
  let pos=0;
  const read=()=>{if(pos>=buffer.length) throw Error('truncated records');return buffer[pos++];};
  const leb=()=>{
    let value=0,factor=1;
    for(let i=0;i<8;i++){
      const c=read();value+=(c&127)*factor;
      if(c<128)return value;
      factor*=128;
    }
    throw Error('bad varint');
  };
  const res=[];
  while(pos<buffer.length){
    const tag=read();
    if(tag===2)res.push(leb());
    else if(tag===0 || tag===1){
      const len=leb();
      if(len>1e6 || pos+len>buffer.length)throw Error('record overflow');
      let data=buffer.subarray(pos,pos+len).toString('utf8');pos+=len;
      if(tag===1){data=Number(data);if(!Number.isFinite(data))throw Error('bad numeric record');}
      res.push(data);
    }else throw Error('unknown record tag');
  }
  return res;
}

function vdot(a,b){return a[0]*b[0]+a[1]*b[1]+a[2]*b[2];}
function vcross(a,b){return [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];}
function circleRot(vec,mode){
  const [x,y,z]=vec;
  switch(mode){
    case 'x90':return [x,-z,y];
    case 'x270':return [x,z,-y];
    case 'y90':return [z,y,-x];
    case 'y180':return [-x,y,-z];
    case 'y270':return [-z,y,x];
    case 'z90':return [-y,x,z];
    case 'z180':return [-x,-y,z];
    case 'z270':return [y,-x,z];
    default:throw Error('unknown vector rotation');
  }
}
function rotMode(src) {
  const m=/\((?:(\d+)\*)?\w+\(0\),0,0\)/.exec(src);
  if(m)return 'x'+(Number(m[1]||1)*90);
  const n=/\(0,(?:(\d+)\*)?\w+\(0\),0\)/.exec(src);
  if(n)return 'y'+(Number(n[1]||1)*90);
  const o=/\(0,0,(?:(\d+)\*)?\w+\(0\)\)/.exec(src);
  if(o)return 'z'+(Number(o[1]||1)*90);
  throw Error('unsupported CFrame orientation');
}
function xorStream(buf,fn,unit=64) {
  const out=Buffer.from(buf);
  let cumulative=0;
  for(let i=0;i<out.length;i++){
    const batch=Math.floor(i/unit);
    if(i%unit===0)var seed=xor(fn(batch),(batch*65599)>>>0);
    seed=step(seed);
    const raw=out[i];
    out[i]=raw^((seed^cumulative)&255);
    cumulative=(cumulative*31+raw)%16777216;
  }
  return out;
}

function stageOne(src) {
  const m=/local (\w+)=178 local \w+=\w+\(\{"([^"]+)"\},\1\)/.exec(src);
  if(!m) throw Error('first geometry table not found');
  const part=src.slice(m.index,m.index+1500);
  const v=/=\w+\((\d+)\+\(\w+%256\)\*(\d+),(\d+),(\d+)\)/.exec(part);
  const args=[...part.matchAll(/\b\w+\((\d+),(\d+),(\d+)\)/g)].map(x=>x.slice(1).map(Number));
  if(!v || args.length<2)throw Error('first stage parameters missing');
  const [base,inc,y,z]=v.slice(1).map(Number),u=args[0],w=args[1];
  const rot=rotMode(part.slice(0,500));
  const bytes=unpack85(m[2],178);
  const out=xorStream(bytes,b=>{
    const vec=[base+(b%256)*inc,y,z];
    const cross=vcross(vec,u);
    return vdot(vec,u)+((vdot(cross,w)+Math.floor(vdot(circleRot(vec,rot),u)+.5))%1048576+1048576)%1048576;
  });
  const items=typedData(out);
  if(items.length!==20 || items[0]!=='Instance' || items[3]!=='Path2D')throw Error('first stage key validation failed');
  return items;
}

function stageTwo(src) {
  const m=/local (\w+)=(7\d\d) local \w+=\w+\(\{"([^"]+)"\},\1\)/.exec(src);
  if(!m)throw Error('second geometry table not found');
  const part=src.slice(m.index,m.index+2000);
  const path=/\b\w+\((\d+)\+(\w+),(\d+)\+\2\)\),\w+\(\w+\((\d+),(\d+)\),\w+\((-?\d+),(-?\d+)\)/.exec(part);
  const vec=/\b\w+\(\w+\+(\d+),\w+\+(\d+),(\d+)\)local \w+=\w+\((\d+),(\d+),(\d+)\)/.exec(part);
  const weights=/\+\(\((.*?)\)%1048576\)/.exec(part);
  if(!path || !vec || !weights)throw Error('second stage geometry not understood');
  const [xa,ya,px,py,tx,ty]=[path[1],path[3],path[4],path[5],path[6],path[7]].map(Number);
  const [bx,by,bz,ux,uy,uz]=vec.slice(1).map(Number);
  const ww=[...weights[1].matchAll(/\*(\d+)/g)].map(x=>Number(x[1]));
  if(ww.length!==3)throw Error('second stage weights invalid');
  const raw=unpack85(m[3],Number(m[2]));
  const out=xorStream(raw,b=>{
    const px0=Math.floor((3*(xa+8*(b%256))+3*(px+tx)+px)/8+.5);
    const py0=Math.floor((3*(ya+8*(b%256))+3*(py+ty)+py)/8+.5);
    const v=[px0+bx,py0+by,bz];
    return vdot(v,[ux,uy,uz])+((vdot(vcross(v,[ux,uy,uz]),ww)%1048576)+1048576)%1048576;
  });
  const items=typedData(out);
  if(items.length!==120 || items[1]!=='math' || items[3]!=='Frame')throw Error('second stage key validation failed');
  return items;
}

function stageThree(src,second) {
  const m=/local (\w+)=\w+\[120\]local \w+=\w+\(\{"([^"]+)"\},\1\)/.exec(src);
  if(!m)throw Error('third geometry table not found');
  const part=src.slice(m.index+ m[0].length,m.index+m[0].length+1800);
  const rotation=rotMode(part.slice(0,130));
  const a=i=>second[i-1];
  const raw=unpack85(m[2],a(120));
  const out=xorStream(raw,b=>{
    const q=b%256;
    const px=Math.floor((3*(a(81)+8*q)+3*(a(79)+a(83))+a(79))/8+.5);
    const py=Math.floor((3*(a(82)+8*q)+3*(a(80)+a(84))+a(80))/8+.5);
    const v=[px+a(85),py+a(86),a(87)],w=[a(88),a(89),a(90)],weights=[a(93),a(94),a(95)];
    const rr=circleRot(v,rotation).map(x=>Math.floor(x+.5));
    const e=(px%a(98)+1)+(py%a(98)+1)+((px+py)%a(98)+1);
    const n=vdot(vcross(v,w),weights)+vdot(rr,weights)+e;
    return vdot(v,w)+((n%a(96))+a(96))%a(96);
  });
  const items=typedData(out);
  if(items.length<70 || !items.includes('UDim2') || !items.includes('Vector3') || !items.includes('Path2D'))throw Error('third stage key validation failed');
  return items;
}

function readConfig(src, data) {
  const p = /for (\w+)=(\w+)\[(\d+)\],\2\[(\d+)\]do if \1~=\2\[(\d+)\]and \1~=\2\[(\d+)\]/.exec(src);
  if (!p) throw Error('VM alphabet definition not found');
  const A = i => data[i - 1];
  const part = src.slice(p.index, p.index + 2000);
  const seed = /local \w+=\w+\[(\d+)\]for \w+=#\w+,2,-1/.exec(part);
  const radix = /for \w+=1,\w+\[(\d+)\]do \w+\[\w+\[\w+\]\]=\w+-1/.exec(part);
  if (!seed || !radix) throw Error('VM alphabet seed or radix not found');
  const glyphs = [];
  for (let c = A(+p[3]); c <= A(+p[4]); c++) if (c !== A(+p[5]) && c !== A(+p[6])) glyphs.push(c);
  let state = A(+seed[1]);
  for (let i = glyphs.length; i >= 2; i--) {
    state = step(state);
    const k = state % i;
    [glyphs[i-1], glyphs[k]] = [glyphs[k],glyphs[i-1]];
  }
  const base = A(+radix[1]);
  const alphabet = glyphs.slice(0,base);
  if (base < 85 || base > 92 || new Set(alphabet).size !== base) throw Error('invalid VM alphabet');
  const dict = new Map(alphabet.map((c,i)=>[c,i]));
  const call = /return \w+\(\{((?:\w+\[1\],?)+)\}\)/g;
  let matches, names;
  while ((matches=call.exec(src))) {
    const list = [...matches[1].matchAll(/(\w+)\[1\]/g)].map(m=>m[1]);
    if (list.length >= 2) { names=list; break; }
  }
  if (!names) throw Error('VM byte stream table sequence missing');
  const chunks = [];
  for (const name of names) {
    const m = new RegExp('\\b'+name+'\\[1\\]=\\{3,(?:"([^"]*)"|\\(?(\\w+)\\[(\\d+)\\]\\)?),\\s*(?:(\\w+)\\[(\\d+)\\]|(\\d+))\\}').exec(src);
    if (!m) throw Error('VM block '+name+' missing');
    const block = m[1] !== undefined ? m[1] : A(+m[3]);
    const len = m[6]!==undefined?+m[6]:A(+m[5]);
    if (!Number.isInteger(len) || len < 0 || len > 20000000 || typeof block !== 'string' || block.length !== Math.ceil(len / 4) * 5) throw Error('invalid VM block length');
    const bytes = Buffer.alloc(Math.ceil(len/4)*4);
    for (let i=0;i<block.length;i+=5) {
      let val=0;
      for (let j=0;j<5;j++) {
        const digit=dict.get(block.charCodeAt(i+j));
        if (digit===undefined) throw Error('invalid VM digit in '+name);
        val=val*base+digit;
      }
      if (val>0xffffffff) throw Error('VM base85 overflow');
      bytes.writeUInt32BE(val>>>0,i/5*4);
    }
    chunks.push(bytes.subarray(0,len));
  }
  const row = /\{\{\{([^{}]+)\}\}\}/.exec(src);
  if (!row) throw Error('VM geometry row missing');
  const nums=row[1].split(',').map(item=> {
    const n=item.trim();
    if (/^-?\d+$/.test(n))return +n;
    const m=/^(-?)\w+\[(\d+)\]$/.exec(n);
    if (!m) throw Error('unsupported VM geometry expression');
    return (m[1] === '-' ? -1 : 1)*A(+m[2]);
  });
  if (nums.length !== 11)throw Error('VM geometry row has invalid size');
  const [aA,aC,aD,aE,aF,aG,aH,aI,aJ,aK,aL]=nums;
  const vec=[aF,aG,aH],weight=[aI,aJ,aK],c=Buffer.concat(chunks);
  const bulk = src.slice(row.index,src.indexOf('return aq(',row.index)+500);
  const unitMatch=/local \w+=\w+\[(\d+)\]while \w+>0 and \w+<=#\w+/.exec(bulk);
  const batch=unitMatch ? A(+unitMatch[1]) : 128;
  const factor=/(\w+)\s*=\s*\(\1\*\w+\[(\d+)\]\+\w+\)\%\w+\[(\d+)\]/.exec(bulk);
  const rollingFactor=factor ? A(+factor[2]) : 31;
  const rollingMod=factor ? A(+factor[3]) : 16777216;
  const value4096 = data.indexOf(4096), value1048576=data.indexOf(1048576);
  const modulus=value4096>=0 ? data[value4096] : 4096;
  const limit=value1048576>=0 ? data[value1048576] : 1048576;
  const out=Buffer.alloc(c.length);
  let rolling=0,salt=0;
  for (let i=0;i<c.length;i++) {
    const b=Math.floor(i/batch);
    if(i%batch===0) {
      const v=[Math.floor(aD/2+.5)+aA+b%modulus,Math.floor(3*aL/4+.5)+aC,aE];
      const [x,y,z]=v;
      const rot=[[x,y,z],[-y,x,z],[-x,-y,z],[y,-x,z]][b%4];
      const mix=vdot(vcross(v,vec),weight)+vdot(rot,vec);
      const n=vdot(v,vec)+((mix%limit)+limit)%limit;
      salt=xor(n,(b*65599)>>>0);
    }
    salt=step(salt);
    out[i]=c[i]^((salt^rolling)&255);
    rolling=(rolling*rollingFactor+c[i])%rollingMod;
  }
  const answer = /return 0,[01],\w+\[(\d+)\],\w+\[(\d+)\]/.exec(src);
  const expectedLen=answer?A(+answer[1]):null, expectedHash=answer?A(+answer[2]):null;
  return {out, expectedLen,expectedHash, batch, base, names};
}



function readMultiConfig(src, data) {
  const A = i => data[i - 1];
  const p = /for (\w+)=(\w+)\[(\d+)\],\2\[(\d+)\]do if \1~=\2\[(\d+)\]and \1~=\2\[(\d+)\]/.exec(src);
  if (!p) throw Error('VM alphabet definition not found');
  const part = src.slice(p.index, p.index + 1500);
  const seed = /local \w+=\w+\[(\d+)\]for \w+=#\w+,2,-1/.exec(part);
  const radix = /for \w+=1,\w+\[(\d+)\]do \w+\[\w+\[\w+\]\]=\w+-1/.exec(part);
  if (!seed || !radix) throw Error('VM alphabet seed or radix not found');
  const glyphs=[];
  for (let c=A(+p[3]);c<=A(+p[4]);c++)if(c!==A(+p[5])&&c!==A(+p[6]))glyphs.push(c);
  let state=A(+seed[1]);
  for(let i=glyphs.length;i>=2;i--){state=step(state);const j=state%i;[glyphs[i-1],glyphs[j]]=[glyphs[j],glyphs[i-1]];}
  const base=A(+radix[1]);
  const alphabet=glyphs.slice(0,base);
  if(base<85||base>92||new Set(alphabet).size!==base)throw Error('invalid VM alphabet');
  const dict=new Map(alphabet.map((c,i)=>[c,i]));
  const calls=[...src.matchAll(/return \w+\(\{((?:\w+\[\d+\],?)+)\}\)/g)];
  if(calls.length<2)throw Error('indexed VM streams missing');
  const entries=new Map();
  for(const m of src.matchAll(/\b(\w+)\[(\d+)\]=\{3,(?:"([^"]*)"|\(?(\w+)\[(\d+)\]\)?),\s*(?:(\w+)\[(\d+)\]|(\d+))\}/g)){
    const raw=m[3]!==undefined?m[3]:A(+m[5]);
    const len=m[8]!==undefined?+m[8]:A(+m[7]);
    entries.set(m[1]+'['+m[2]+']',{raw,len});
  }
  const rows=[...src.matchAll(/\{([^{}]+)\}/g)].map(m=>m[1].split(',').map(x=>x.trim())).filter(x=>x.length===11 && x.every(y=>/^-?(?:\w+\[\d+\]|\d+)$/.test(y)));
  if(rows.length<2)throw Error('indexed VM geometry rows missing');
  const geometry=rows.map(row=>row.map(n=>/^-?\d+$/.test(n)?+n:(n[0]==='-'?-1:1)*A(+n.match(/\[(\d+)\]/)[1])));
  const unitMatch=/local \w+=\w+\[(\d+)\]while \w+>0 and \w+<=#\w+/.exec(src.slice(p.index));
  const batch=unitMatch?A(+unitMatch[1]):128;
  const tail=src.slice(p.index);
  const rolling=/\b(\w+)=\(\1\*(\w+)\[(\d+)\]\+\w+\)%\2\[(\d+)\]/.exec(tail);
  if(!rolling)throw Error('macro rolling key definition missing');
  const rollingFactor=A(+rolling[3]);
  const rollingMod=A(+rolling[4]);
  const geometryRef=/\w+\+\w+\+\w+%(\w+)\[(\d+)\],\w+\+\w+,\w+\)/.exec(tail);
  const limitRef=/\w+=\w+\(\w+,\w+,\w+\)\+\(\([^)]*\)%(\w+)\[(\d+)\]\)/.exec(tail);
  if(!geometryRef||!limitRef)throw Error('macro geometry parameters missing');
  const modulus=A(+geometryRef[2]);
  const limit=A(+limitRef[2]);
  const streams=[];
  for(let idx=0;idx<calls.length;idx++){
    const names=[...calls[idx][1].matchAll(/\w+\[\d+\]/g)].map(m=>m[0]);
    const buffers=[];
    for(const name of names){
      const entry=entries.get(name);
      if(!entry)throw Error('VM block '+name+' missing');
      const {raw,len}=entry;
      if(typeof raw!=='string'||!Number.isInteger(len)||len<0||len>20000000||raw.length!==Math.ceil(len/4)*5)throw Error('invalid VM block '+name);
      const bytes=Buffer.alloc(Math.ceil(len/4)*4);
      for(let i=0;i<raw.length;i+=5){
        let val=0;
        for(let j=0;j<5;j++){
          const digit=dict.get(raw.charCodeAt(i+j));
          if(digit===undefined)throw Error('VM alphabet mismatch: '+name);
          val=val*base+digit;
        }
        if(val>0xffffffff)throw Error('VM base85 overflow: '+name);
        bytes.writeUInt32BE(val>>>0,i/5*4);
      }
      buffers.push(bytes.subarray(0,len));
    }
    const encoded=Buffer.concat(buffers);
    const candidates=geometry;
    const expected=[...src.matchAll(/return 0,[01],\w+\[(\d+)\],\w+\[(\d+)\]/g)].map(m=>({length:A(+m[1]),hash:A(+m[2])}));
    let chosen=null;
    for(let row=0;row<candidates.length;row++){
    const [aA,aC,aD,aE,aF,aG,aH,aI,aJ,aK,aL]=candidates[row];
    const vec=[aF,aG,aH],weight=[aI,aJ,aK];
    const out=Buffer.alloc(encoded.length);
    let rolling=0,salt=0;
    for(let i=0;i<encoded.length;i++){
      const b=Math.floor(i/batch);
      if(i%batch===0){
        const v=[Math.floor(aD/2+.5)+aA+b%modulus,Math.floor(3*aL/4+.5)+aC,aE];
        const [x,y,z]=v;
        const rot=[[x,y,z],[-y,x,z],[-x,-y,z],[y,-x,z]][b%4];
        const mix=vdot(vcross(v,vec),weight)+vdot(rot,vec);
        const n=vdot(v,vec)+((mix%limit)+limit)%limit;
        salt=xor(n,(b*65599)>>>0);
      }
      salt=step(salt);
      out[i]=encoded[i]^((salt^rolling)&255);
      rolling=(rolling*rollingFactor+encoded[i])%rollingMod;
    }
    let hash=2779993861;
    for(const b of out){hash=xor(hash,b);hash=xor(hash,hash<<5);hash=xor(hash,hash>>>7);hash=U32(hash+2654435769);}
    if(expected.some(x=>x.length===out.length && x.hash===hash)) { chosen={out,names,batch,base,row:row+1};break; }
    }
    if(!chosen)throw Error('unable to verify VM stream '+(idx+1)+' against any geometry row');
    streams.push(chosen);
  }
  return streams;
}

function parseMacroVm(buffer, proto, src) {
  const found=/local (\w+)=\{\{\{((?:\d+,)+\d+)\},\{/.exec(src);
  if(!found)throw Error('macro register columns missing');
  const cut=src.slice(found.index,found.index+800);
  const seq=/\{\{\{(.+?)\}\}\}/.exec(cut);
  if(!seq)throw Error('macro register schema missing');
  const columns=seq[1].split('},{').map(s=>s.split(',').map(Number))[proto-1];
  if(!columns)throw Error('macro schema index out of range');
  const mask=/^local \w+=\{\{([01](?:,[01])+)\}\}/.exec(src.slice(found.index+seq.index+seq[0].length));
  if(!mask)throw Error('macro encoding mode table missing');
  const mode=mask[1].split(',').map(Number)[proto-1];
  if(mode===undefined)throw Error('macro encoding mode missing');
  let pos=0;
  const take=n=>{if(!Number.isInteger(n)||n<0||pos+n>buffer.length)throw Error('macro bytecode out of bounds '+pos);const v=buffer.subarray(pos,pos+n);pos+=n;return v;};
  const byte=()=>take(1)[0];
  const short=()=>take(2).readUInt16LE(0);
  const word=()=>take(4).readUInt32LE(0);
  const iword=()=>take(4).readInt32LE(0);
  const mag=word(),version=short(),format=short();
  if(mag!==949133472||version!==1||format!==7)throw Error('unrecognized macro bytecode format');
  const vararg=byte(),captures=short(),sz=word(),nshapes=short(),nc=word(),argc=short();
  if(vararg>1||nc>10000||sz>20000000||nshapes>256||captures>1024)throw Error('invalid macro bytecode fields');
  const ups=[];
  for(let i=0;i<captures;i++)ups.push([byte(),short()]);
  const forms=new Map();
  for(let i=0;i<nshapes;i++){
    const op=byte(),n=byte(),f=[];
    if(n===0||n>32||forms.has(op))throw Error('bad macro instruction schema at '+pos);
    for(let j=0;j<n;j++)f.push([byte(),byte()]);
    forms.set(op,f);
  }
  const code=take(sz);
  const constants=[];
  for(let i=0;i<nc;i++){
    const tag=byte();
    if(tag===3)constants.push(null);
    else if(tag===2)constants.push(byte()===1);
    else if(tag===1)constants.push(take(8).readDoubleLE(0));
    else if(tag===0)constants.push(take(short()).toString('utf8'));
    else throw Error('unknown macro constant type at '+pos);
  }
  if(pos!==buffer.length)throw Error('extra data in macro bytecode');
  const instructions=[];
  let at=0;
  function zig(){
    let result=0,scale=1;
    for(let k=0;k<5;k++){
      if(at>=code.length)throw Error('truncated macro operand at '+at);
      const b=code[at++];result+=(b&127)*scale;
      if(b<128)return result%2===0?result/2:-(result+1)/2;
      scale*=128;
    }
    throw Error('unterminated macro zigzag operand');
  }
  while(at<code.length){
    const pc=at+1,op=code[at++],shape=forms.get(op);
    if(!shape)throw Error('unknown macro opcode '+op+' at '+pc);
    const operands=[];
    for(const [n,flags] of shape){
      for(let j=0;j<n;j++){
        if(mode===1||(flags&(1<<j))){
          if(at+4>code.length)throw Error('truncated macro 32-bit operand');
          operands.push(code.readInt32LE(at));at+=4;
        }else operands.push(zig());
      }
    }
    if(operands.length>columns.length)throw Error('too many operands for macro opcode '+op);
    const p={};for(let i=0;i<operands.length;i++)p[mode===1?i+3:columns[i]]=operands[i];
    instructions.push({pc,op,operands,p,next:at+1});
  }
  return {kind:'macro',proto,mode,magic:mag,version,format,vararg,captures,argc,constants,forms:Object.fromEntries(forms),ups,instructions,codeLength:sz};
}

function parseVm(buffer, kind) {
  let pos=0;
  const little=kind==='one';
  const take=n=>{if(n<0 || pos+n>buffer.length)throw Error('VM field past end at '+pos);const b=buffer.subarray(pos,pos+n);pos+=n;return b;};
  const byte=()=>take(1)[0];
  const int16=()=>{const b=take(2);return little?b.readUInt16LE(0):b.readUInt16BE(0);};
  const int32=()=>{const b=take(4);return little?b.readUInt32LE(0):b.readUInt32BE(0);};
  const float=()=>{const b=take(8);return little?b.readDoubleLE(0):b.readDoubleBE(0);};
  const magic=int32(),version=int16(),format=int16();
  if(version!==1 || format!==7)throw Error('not a matching SnowVeil bytecode header');
  let vararg,nc,sz,argc,groups,captures;
  if(kind==='cheeky'){
    nc=int32();vararg=byte();argc=int16();captures=int16();sz=take(4).readUInt32LE(0);groups=take(2).readUInt16LE(0);
  } else if(kind==='one'){
    groups=int16();nc=int32();argc=int16();vararg=byte();sz=int32();captures=int16();
  } else if(kind==='three'){
    vararg=byte();nc=int32();sz=int32();groups=int16();argc=int16();captures=int16();
  } else {
    nc=int32();vararg=byte();sz=int32();argc=int16();groups=int16();captures=int16();
  }
  if(vararg>1 || nc>100000 || sz>10000000 || groups>4096 || captures>4096)throw Error('invalid VM header');
  const constants=[],forms=new Map(),ups=[];
  function readConstants(){
    for(let i=0;i<nc;i++){
      const tag=byte();
      if(kind==='cheeky'){
        if(tag===3)constants.push(null);
        else if(tag===0)constants.push(byte()===1);
        else if(tag===1)constants.push(float());
        else if(tag===2)constants.push(take(int32()).toString('utf8'));
        else throw Error('invalid VM constant type');
      } else if(kind==='one') {
        if(tag===2)constants.push(null);
        else if(tag===3)constants.push(byte()===1);
        else if(tag===1)constants.push(float());
        else if(tag===0)constants.push(take(int16()).toString('utf8'));
        else throw Error('invalid VM constant type');
      }else{
        if(tag===2 && kind==='template')constants.push(null);
        else if(tag===0 && kind==='three')constants.push(null);
        else if(tag===1)constants.push(byte()===1);
        else if(tag===(kind==='template'?0:2))constants.push(float());
        else if(tag===3)constants.push(take(kind==='three'?int32():int16()).toString('utf8'));
        else throw Error('invalid VM constant type');
      }
    }
  }
  function readSchemas(){
    for(let i=0;i<groups;i++){
      const op=byte(),n=byte(),f=[];
      if(n===0 || n>32 || forms.has(op))throw Error('bad VM instruction format');
      for(let j=0;j<n;j++)f.push([byte(),byte()]);
      forms.set(op,f);
    }
  }
  function readCaptures(){
    for(let i=0;i<captures;i++)ups.push(kind==='three'?[byte(),int16()]:[int16(),byte()]);
  }
  let code;
  if(kind==='cheeky'){code=take(sz);readConstants();readSchemas();readCaptures();}
  if(kind==='template'){readConstants();readCaptures();code=take(sz);readSchemas();}
  if(kind==='one'){readCaptures();code=take(sz);readSchemas();readConstants();}
  if(kind==='three'){readSchemas();readConstants();code=take(sz);readCaptures();}
  if(pos!==buffer.length)throw Error('trailing VM data');
  const instructions=[];
  const columns=kind==='cheeky'?[3,2,1]:kind==='one'?[3,1,2]:kind==='three'?[3,2,4,1]:[2,1,3];
  let at=0;
  function zig(){
    let result=0,fac=1;
    for(let i=0;i<5;i++){
      if(at>=code.length)throw Error('truncated VM operand');
      const b=code[at++];result+=(b&127)*fac;
      if(b<128)return result%2===0?result/2:-(result+1)/2;
      fac*=128;
    }
    throw Error('unterminated zigzag integer');
  }
  while(at<code.length){
    const pc=at+1,op=code[at++],shape=forms.get(op);
    if(!shape)throw Error('unknown VM opcode '+op+' at '+pc);
    const operands=[];
    for(const [n,flags] of shape){
      for(let j=0;j<n;j++){
        if(kind==='one' || kind==='cheeky' || (flags&(1<<j))){
          if(at+4>code.length)throw Error('VM immediate out of bounds');
          operands.push(code.readInt32LE(at));at+=4;
        }else operands.push(zig());
      }
    }
    if(operands.length>columns.length)throw Error('VM instruction has too many arguments');
    const p={};for(let i=0;i<operands.length;i++)p[columns[i]]=operands[i];
    instructions.push({pc,op,operands,p,next:at+1});
  }
  return {magic,version,format,kind,vararg,argc,constants,forms:Object.fromEntries(forms),ups,instructions,codeLength:sz};
}

function lift(vm, metadata) {
  const A = i => metadata[i - 1];
  const mod = (a,b) => ((a%b)+b)%b;
  const match = x => typeof x==='string' && /^[A-Za-z_][A-Za-z_0-9]*$/.test(x);
  const str=x=>JSON.stringify(x).replace(/\\u2028/g,'\\226\\128\\168').replace(/\\u2029/g,'\\226\\128\\169');
  const literal=x=>x===null?'nil':typeof x==='string'?str(x):typeof x==='number'?(Number.isFinite(x)?String(x):'nil'):x?'true':'false';
  const name=x=>match(x)?x:'_G['+str(x)+']';
  const ref=(base,key)=>base+'['+str(key)+']';
  const reg=[], statements=[];
  let top=vm.argc;
  for(let i=0;i<vm.argc;i++)reg[i]={s:'REV_'+(i+1)};
  function assign(k,s) {
    if(!Number.isInteger(k) || k<0 || k>=32 || typeof s!=='string')throw Error('invalid VM register');
    reg[k]={s}; top=Math.max(top,k+1);
  }
  function constant(i) {
    if(!Number.isInteger(i)||i<0||i>=vm.constants.length)throw Error('bad constant index '+i);
    return vm.constants[i];
  }
  function expr(k){
    if(!reg[k])throw Error('uninitialized register '+k);
    return reg[k].s;
  }
  function call(k,n,r) {
    if(!Number.isInteger(n) || n < -1 || n >32 || !Number.isInteger(r) || r < -1 || r >32)throw Error('unsupported VM call');
    const cnt=n===-1 ? Math.max(0,top-k-1) : n;
    if(k+cnt>=32)throw Error('VM call exceeds register bounds');
    const fn=expr(k);
    const arg=[];for(let i=1;i<=cnt;i++)arg.push(expr(k+i));
    let invocation=fn+'('+arg.join(', ')+')';
    const member=/^(.*)\["([A-Za-z_][A-Za-z_0-9]*)"\]$/.exec(fn);
    if(member && arg[0]===member[1])invocation=member[1]+':'+member[2]+'('+arg.slice(1).join(', ')+')';
    if(r===0) {statements.push(invocation);top=k;return;}
    if(r===1 || r===-1) {
      if(r===-1 && !/^(?:game\["HttpGet"\]|game\.HttpGet|tostring|tonumber|loadstring)$/.test(fn))throw Error('variable-result call cannot be lifted safely');
      assign(k,invocation);top=k+1;
      return;
    }
    throw Error('multi-result VM calls not yet supported');
  }
  let done=false;
  for(const inst of vm.instructions) {
    const {pc,op,p,operands:o}=inst;
    if(done)throw Error('code after return');
    if(vm.kind==='cheeky') {
      const k=x=>mod(x-1,2);
      if(op===A(13)){
        const dst=k(o[0]-A(14)-(pc%A(15))*3);
        const idx=xor(xor(o[1],A(16)),(pc&A(17)),(o[0]-A(14)-(pc%A(15))*3)<<2);
        assign(dst,name(constant(idx)));
      }else if(op===A(9)){
        const dst=k(o[0]+A(10)-(pc%A(11))*2),src=k(o[1]-A(12));
        assign(dst,expr(src));
      }else if(op===A(19)){
        const dst=k(xor(o[0],A(20))),idx=o[1]+A(21)-(pc%A(11));
        assign(dst,literal(constant(idx)));
      }else if(op===A(4)){
        const raw=o[0]+(pc%3===2?A(5):A(6));
        call(k(raw),o[1],o[2]);
      }else if(op===A(18)){
        const idx=o[1]-(pc%7===4?A(22):A(23));
        const start=k(idx),n=o[0];
        if(n>0){const terms=[];for(let i=0;i<n;i++)terms.push(expr(start+i));statements.push('return '+terms.join(', '));}
        done=true;
      }else throw Error('unsupported cheeky opcode '+op);
    }else if(vm.kind==='template') {
      if(op===A(3)){
        const dst=mod((xor(xor(p[1],A(7)),(pc&A(8))<<2)-1),2);
        const i=p[2]+(pc%3===1?A(9):A(10));assign(dst,name(constant(i)));
      }else if(op===5){
        const key=p[2]+A(4)+(pc%A(5))*3;
        const dst=mod(key-1,2),src=mod(xor(xor(p[1],A(6)),key)-1,2);
        assign(dst,expr(src));
      }else if(op===A(12)){
        const dst=mod(xor(p[2],A(13))-1,2),idx=p[1]+(pc%3===2?A(14):A(15));
        assign(dst,literal(constant(idx)));
      }else if(op===A(2)){
        const idx=p[1]+(pc%2===0?A(18):A(19));
        call(mod(idx-1,2),p[2],p[3]);
      }else if(op===A(11)){
        const idx=p[1]+(pc%7===1?A(16):-A(17));
        const start=mod(idx-1,2),n=p[2];
        if(n>0){const terms=[];for(let i=0;i<n;i++)terms.push(expr(start+i));statements.push('return '+terms.join(', '));}
        done=true;
      }else throw Error('unsupported template opcode '+op);
    }else if(vm.kind==='one') {
      if(op===A(17)){
        const dst=mod(o[0]+A(18)-1,2);
        const idx=o[1]+(pc%2===0?A(19):A(20));assign(dst,name(constant(idx)));
      }else if(op===A(14)){
        const dst=mod(o[1]+A(15)-(pc%A(9))-1,2),src=mod(o[0]+A(16)-1,2);
        assign(dst,expr(src));
      }else if(op===A(10)){
        const dst=mod(o[1]+A(11)-1,2),idx=xor(xor(o[0],A(12)),pc&A(13));
        assign(dst,literal(constant(idx)));
      }else if(op===A(2)){
        const idx=o[2]+(pc%5===2?-A(3):A(4));
        call(mod(idx-1,2),o[1],o[0]);
      }else if(op===A(7)){
        const idx=o[1]+A(8)-(pc%A(9))*2;
        const start=mod(idx-1,2),n=o[0];
        if(n>0){const terms=[];for(let i=0;i<n;i++)terms.push(expr(start+i));statements.push('return '+terms.join(', '));}
        done=true;
      }else throw Error('unsupported little-endian opcode '+op);
    }else if(vm.kind==='three'){
      const rr=x=>mod((x-3)*3,4);
      if(op===A(9)){
        const k=p[3]-12+(pc%A(7))*3;
        const idx=p[2]-A(10)-(pc%A(7))*3;
        assign(rr(k),name(constant(idx)));
      }else if(op===10){
        const k=p[3]-A(6)+(pc%A(7))*3,src=p[2]+A(8);
        assign(rr(k),expr(rr(src)));
      }else if(op===A(5)){
        const idx=p[3]+A(12)+(pc%A(13))*2;
        const k=p[2]+A(11);
        assign(rr(k),name(constant(idx)));
        const dest=p[1]-A(14)-(pc%A(15));
        const idx2=p[4]+(pc%2===1?-A(16):A(17));
        assign(rr(dest),literal(constant(idx2)));
      }else if(op===A(19)){
        const k=xor(xor(p[2],A(20)),(pc&A(13))<<4);
        const dest=rr(k);
        const idx=p[3]+A(21)-(pc%A(7))*2;
        assign(dest,ref(expr(mod(dest+1,4)),constant(idx)));
      }else if(op===A(18)){
        const k=xor(xor(p[2],A(27)),(pc&A(28))<<4);
        call(rr(k),p[4],p[3]);
      }else if(op===A(23)){
        const k=p[2]+A(24)+(pc%A(7))*3;
        call(rr(k),p[3],p[4]);
      }else if(op===A(4)){
        const k=p[2]+(pc%5===4?A(29):A(30));
        const start=rr(k),n=p[3];
        if(n>0){const terms=[];for(let i=0;i<n;i++)terms.push(expr(start+i));statements.push('return '+terms.join(', '));}
        done=true;
      }else throw Error('unsupported four-register VM opcode '+op);
    }
  }
  if(!done)throw Error('VM does not terminate in a recognized return');
  if(statements.length===0)throw Error('VM program has no visible statements');
  return '-- ts file has been generated at %rev\n'+statements.join('\n')+'\n';
}

function liftMacro(streams, z){
const A=i=>z[i-1], mask=(n,m)=>n&m, mx=(n,m)=>((n%m)+m)%m;
const bit=(...a)=>a.reduce((x,y)=>x^y,0), key=x=>typeof x==='string'?JSON.stringify(x):x===null?'nil':String(x);
const byProto=new Map(streams.map(s=>[s.vm.proto,s.vm]));
const functions=new Map();
const localName=id=>'REV_F'+id;
for(const id of [...byProto.keys()].filter(x=>x!==1).sort((a,b)=>a-b)){
const vm=byProto.get(id), regs=new Map(), lines=[], args=Array.from({length:vm.argc},(_,i)=>`REV_A${i+1}`);
args.forEach((x,i)=>regs.set(i,x));
const val=r=>{if(!Number.isInteger(r)||r<0||r>1000)throw Error('invalid register '+r+' in prototype '+id); if(!regs.has(r))throw Error('uninitialized register '+r+' in prototype '+id);return regs.get(r)};
const put=(r,e)=>{if(!Number.isInteger(r)||r<0||r>1000)throw Error('invalid destination '+r+' in prototype '+id);regs.set(r,e)};
const k=i=>{if(!Number.isInteger(i)||i<0||i>=vm.constants.length)throw Error('invalid constant '+i+' in prototype '+id);return key(vm.constants[i])};
const ret=(r,n)=>{if(n===-1)throw Error('variable return count not yet supported');if(n<0||n>100)throw Error('invalid return count '+n); lines.push('return'+(n>0?' '+Array.from({length:n},(_,i)=>val(r+i)).join(', '):''))};
for(const it of vm.instructions){
const pc=it.pc,op=it.op,p=vm.mode===1?Object.fromEntries(it.operands.map((v,i)=>[i+3,v])):it.p;
if(id===2){
 if(op===6){const a=p[5]-11,b=bit(p[3],A(52),(pc&A(53))<<2,a<<1),c=p[4]-A(43),d=p[6]+A(54),e=p[7]-A(55)-(pc%A(32))*3;put(mask(a-3,3),`(${val(mask(b-3,3))} * ${val(mask(c-3,3))})`);put(mask(d-3,3),k(e))}
 else if(op===13){const a=p[4]-A(56)-(pc%A(32))*3,b=p[3]-A(57)-(pc%A(11))*2+a;put(mask(a-3,3),val(mask(b-3,3)))}
 else if(op===98){const a=p[5]+A(28),b=p[4]-A(10),c=p[3]+A(61)-(pc%A(32));put(mask(a-3,3),`(${val(mask(b-3,3))} + ${val(mask(c-3,3))})`)}
 else if(op===253){const a=p[4]+((pc&1)===0?-A(59):A(60));ret(mask(a-3,3),p[3])}
 else throw Error('unknown P2 opcode '+op);
}else if(id===3){
 if(op===25){const a=p[3]+A(72),b=p[2]-(pc%3===2?A(73):A(74));put(mx(a-1,4),k(b))}
 else if(op===51){const a=p[1]+A(34)-(pc%A(32))*3,b=bit(p[2],A(76)),c=p[3]+A(77);put(mx(a-1,4),`(${val(mx(b-1,4))} * ${val(mx(c-1,4))})`)}
 else if(op===253){const a=p[3]-A(32)+(pc%A(32))*2,b=p[2]+A(16)-(pc%A(34))*2+a;put(mx(a-1,4),val(mx(b-1,4)))}
 else if(op===111){const a=p[3]+7-(pc%A(11));ret(mx(a-1,4),p[2])}
 else throw Error('unknown P3 opcode '+op);
}else if(id===4){
 if(op===22){const a=bit(p[1],A(62),(pc&A(16))<<3),b=p[3]-A(48)-(pc%A(11))*3;put(mx(a*3,4),k(b))}
 else if(op===52){const a=p[1]+((pc&1)===0?A(63):-A(64)),b=p[3]+A(65);put(mx(a*3,4),val(mx(b*3,4)))}
 else if(op===109){const a=bit(p[2],A(68)),b=p[1]+(pc%3===2?A(69):A(70)),c=p[3]-A(42)-(pc%A(32));put(mx(a*3,4),`(${val(mx(b*3,4))} + ${val(mx(c*3,4))})`)}
 else if(op===199){const a=p[3]-A(28)-(pc%A(34))*3;ret(mx(a*3,4),p[1])}
 else throw Error('unknown P4 opcode '+op);
}else if(id===5){
 if(op===60){const a=p[4]-A(28),b=p[3]-6+(pc%A(11))*2;put(mx(a-2,4),k(b))}
 else if(op===106){const a=p[4]+A(106),b=p[3]-(pc%7===3?A(107):A(108));put(mx(a-2,4),val(mx(b-2,4)))}
 else if(op===31){const a=p[4]+A(101)+(pc%A(34))*3,b=p[5]+((a%3)===1?A(102):-A(103)),c=p[3]-A(39);put(mx(a-2,4),`(${val(mx(b-2,4))} == ${val(mx(c-2,4))})`)}
 else if(op===104){const a=p[4]+((pc&1)===0?-A(104):A(105));ret(mx(a-2,4),p[3])}
 else throw Error('unknown P5 opcode '+op);
}else if(id===6){
 if(op===83){const a=p[2]-A(61)-(pc%A(32));ret(mask((a-3)*3,3),p[3])}
 else if(op===204){const a=bit(p[2],A(84),pc&A(34)),b=p[3]-A(42),c=p[1]+(pc%7===6?-A(85):A(86));put(mask((a-3)*3,3),`(${val(mask((b-3)*3,3))} * ${val(mask((c-3)*3,3))})`)}
 else if(op===212){const a=p[2]+A(61)-(pc%A(11))*3,b=p[3]+((pc&1)===1?A(81):-A(82));put(mask((a-3)*3,3),val(mask((b-3)*3,3)))}
 else throw Error('unknown P6 opcode '+op);
}else if(id===7){
 if(op===111){const a=p[2]-A(98),b=p[3]+(a%3===2?A(99):A(100));put(mask((a-2)*3,3),val(mask((b-2)*3,3)))}
 else if(op===26){const a=bit(p[2],A(94),(pc&A(53))<<3),b=bit(p[3],A(95),a),c=p[1]-A(96);put(mask((a-2)*3,3),`(${val(mask((b-2)*3,3))} + ${val(mask((c-2)*3,3))})`)}
 else if(op===207){const a=p[3]-A(79)-(pc%A(32));ret(mask((a-2)*3,3),p[2])}
 else throw Error('unknown P7 opcode '+op);
}else if(id===8){
 if(op===47){const a=p[3]+A(55)+(pc%A(34)),b=p[4]-A(55)-(pc%A(34))-a;put(mx((a-1)*3,4),k(b))}
 else if(op===40){const a=p[3]+A(72)+(pc%A(34))*3,b=p[4]+A(88);put(mx((a-1)*3,4),val(mx((b-1)*3,4)))}
 else if(op===150){const a=p[3]+A(77),b=p[4]+A(92)-(pc%A(11))*2-a*2,c=p[5]-A(93)-a*2;put(mx((a-1)*3,4),`(${val(mx((b-1)*3,4))} + ${val(mx((c-1)*3,4))})`)}
 else if(op===197){const a=p[3]+A(90)+(pc%A(32));ret(mx((a-1)*3,4),p[4])}
 else throw Error('unknown P8 opcode '+op);
}else throw Error('unknown proto '+id);
}
if(!lines.some(x=>x.startsWith('return')))throw Error('no return in prototype '+id);
functions.set(id,`local function ${localName(id)}(${args.join(', ')})\n${lines.map(x=>'    '+x).join('\n')}\nend`);
}
const main=byProto.get(1);if(!main)throw Error('main prototype missing');
const regs=new Map(), stmts=[];
const reg=r=>{if(!Number.isInteger(r)||r<0||r>1000)throw Error('bad main register '+r);if(!regs.has(r))throw Error('main register '+r+' read before initialization');return regs.get(r)};
const put=(r,e)=>{if(!Number.isInteger(r)||r<0||r>1000)throw Error('bad main dest '+r);regs.set(r,e)};
const k=i=>{if(!Number.isInteger(i)||i<0||i>=main.constants.length)throw Error('invalid main constant '+i);return main.constants[i]};
const rk=n=>mask((n-5)*7,15);
const storeK=(r,i)=>put(r,key(k(i)));
let pending=null;
const call=(r,n,result)=>{
  if(n<-1||n>100||result<-1||result>100)throw Error('invalid call arity');
  let terms=[];
  if(n===-1){
    if(!pending||pending.start<r+1)throw Error('missing dynamic call arguments at register '+r);
    for(let x=r+1;x<pending.start;x++)terms.push(reg(x));
    terms.push(pending.expr);
  } else for(let x=0;x<n;x++)terms.push(reg(r+1+x));
  const expr=`${reg(r)}(${terms.join(', ')})`;
  if(result===-1){pending={start:r,expr};put(r,expr)}
  else if(result>0){const name='REV_R'+stmts.length;stmts.push('local '+name+' = '+expr);put(r,name);for(let i=1;i<result;i++)put(r+i,name+'_'+i);pending=null}
  else {stmts.push(expr);pending=null}
};
for(const it of main.instructions){
const p=main.mode===1?Object.fromEntries(it.operands.map((v,i)=>[i+3,v])):it.p,op=it.op,pc=it.pc;
if(op===13){const a=p[4]-(pc%3===0?A(3):A(4)),b=p[3]+(pc%5===3?A(5):-A(6));put(rk(a),String(k(b)))}
else if(op===64){const a=p[3]+A(9),b=p[4]-A(10)+(pc%A(11))*3;storeK(rk(a),b)}
else if(op===71){const a=p[3]+(pc%5===2?-A(12):A(13));call(rk(a),p[5],p[4])}
else if(op===17){const a=p[4]+(pc%3===2?-A(18):A(19)),b=bit(p[3],A(20),a<<1);put(rk(a),reg(rk(b)))}
else if(op===31){const a=p[4]+A(21),b=p[3]+(pc%7===2?A(22):-A(23)),c=p[6]+(pc%5===1?-A(24):-A(25)),d=p[5]+A(26),e=bit(p[7],A(27)),f=p[8]-A(28)-(pc%A(11));storeK(rk(a),b);put(rk(c),reg(rk(d)));storeK(rk(e),f)}
else if(op===128){const a=p[5]+A(31)-(pc%A(32))*3;call(rk(a),p[3],p[4])}
else if(op===141){const a=bit(p[5],A(33),(pc&A(34))<<2);call(rk(a),p[4],p[3])}
else if(op===240){const a=p[4]+A(36),b=p[3]+A(37)+(pc%A(32))*2;put(rk(a),localName(b+1))}
else if(op===192){const a=p[4]+(pc%5===2?A(39):A(40)),n=p[3];stmts.push('return'+(n?' '+Array.from({length:n},(_,i)=>reg(rk(a)+i)).join(', '):''))}
else if(op===101){const a=p[4]+A(21)+(pc%A(32))*3,b=p[3]-A(43);put(rk(a),reg(rk(b)))}
else if(op===104){const a=p[4]-A(28),b=p[3]-A(44)+(pc%A(34))*2,c=bit(p[6],A(45)),d=bit(p[5],A(46),(pc&A(34))<<2),e=p[8]-A(47)+(pc%A(11))*2,f=p[7]-A(48),g=p[10]+A(49)+(pc%A(11))*2,h=p[9]+((pc&1)===1?-A(50):A(51));put(rk(a),String(k(b)));storeK(rk(c),d);put(rk(e),reg(rk(f)));storeK(rk(g),h)}
else throw Error('unknown main opcode '+op+' at '+pc);
}
const header='-- ts file has been generated at %rev\n';
return header+[...functions.values()].join('\n\n')+'\n\n'+stmts.join('\n')+'\n';
}


function main(){
  const args=process.argv.slice(2),file=args.find(x=>!x.startsWith('-'));
  const idx=args.indexOf('-o');
  if(!file || (idx!==-1&&!args[idx+1]))throw Error('usage: node deobf.js input.lua -o output.lua');
  const dest=idx===-1?path.join(path.dirname(file),'deobfuscated.lua'):args[idx+1];
  let src=fs.readFileSync(file,'utf8');
  const bad=findBadvm(src);
  if(bad){src=restoreBadvm(unpackBadvm(bad.blocks,bad.seed)).toString('utf8');console.log('[+] outer loader decoded');}
  const stage1=stageOne(src),stage2=stageTwo(src),stage3=stageThree(src,stage2);
  let multi=false, streams;
  try {
    streams=[readConfig(src,stage3)];
  } catch(err) {
    if(!/VM byte stream table sequence missing/.test(err.message))throw err;
    streams=readMultiConfig(src,stage3);
    multi=true;
  }
  if(multi){
    const expected=[...src.matchAll(/return 0,[01],\w+\[(\d+)\],\w+\[(\d+)\]/g)].map(m=>({length:stage3[+m[1]-1],hash:stage3[+m[2]-1]}));
    const checksumPos=stage3.indexOf(2779993861);
    if(checksumPos<0||stage3[checksumPos+1]!==2654435769)throw Error('unknown VM checksum');
    const results=[];
    for(let i=0;i<streams.length;i++){
      const cfg=streams[i];
      let hash=stage3[checksumPos];
      for(const b of cfg.out){hash=xor(hash,b);hash=xor(hash,hash<<5);hash=xor(hash,hash>>>7);hash=U32(hash+stage3[checksumPos+1]);}
      if(!expected.some(v=>v.length===cfg.out.length&&v.hash===hash))throw Error('VM stream '+(i+1)+' integrity mismatch');
      results.push({vm:parseMacroVm(cfg.out,cfg.row,src),hash,length:cfg.out.length});
    }
    const source=liftMacro(results,stage3);
    fs.writeFileSync(dest,source,'utf8');
    console.log('[+] reconstructed '+results.length+' VM functions');
    console.log('[+] '+dest);
    return;
  }
  const cfg=streams[0];
  if(cfg.out.length!==cfg.expectedLen)throw Error('VM length validation failed');
  const start=stage3.indexOf(2779993861);
  if(start<0||stage3[start+1]!==2654435769)throw Error('unknown VM checksum');
  let hash=stage3[start];
  for(const b of cfg.out){hash=xor(hash,b);hash=xor(hash,hash<<5);hash=xor(hash,hash>>>7);hash=U32(hash+stage3[start+1]);}
  if(hash!==cfg.expectedHash)throw Error('VM integrity mismatch');
  console.log(`[+] verified ${cfg.out.length} VM bytes`);
  let vm=null,err=null;
  for(const kind of ['template','one','three','cheeky']){
    try{vm=parseVm(cfg.out,kind);break;}catch(e){err=e;}
  }
  if(!vm)throw Error('unsupported VM binary: '+err.message);
  console.log(`[+] decoded ${vm.instructions.length} instructions (${vm.kind})`);
  const source=lift(vm,stage3);
  fs.writeFileSync(dest,source,'utf8');
  console.log('[+] '+dest);
}
try{main();}catch(e){console.error('[-] '+e.message);process.exitCode=1;}
