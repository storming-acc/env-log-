#!/usr/bin/env python3
"""Instruction-level, non-executing lifting to ordinary Lua control flow.
This is intentionally NOT an original source decompiler: opaque VM constructs
produce explicit failures and notes; no silent invented behavior.
"""
import json, re, argparse, sys
from pathlib import Path
from vm_codegen import statement,edges,key_const, resolve_const,linear_path

GLOBAL={'1':'workspace','15':'print','29':'type','31':'getmetatable','85':'pcall','109':'rawset','111':'rawget','163':'typeof','195':'rawequal','224':'game','227':'UDim2','236':'Instance'}

# 'instruction' expressions originate in recovered static VM semantics.  Lift
# only operations for which source-level notation has been recovered.
def convert(row, sem, pid, parsed_meta, constants):
    a=row['operands'];op=row['vm_opcode'];pc=row['pc']
    dst=a.get('1',0);src=a.get('2',0); c=a.get('4',0)
    r=lambda n:f'r{n}'
    code=sem['expression']
    if op == 247:return [f'goto L{row["jump_target"]:04d}']
    if op == 203:return [f'{r(dst)} = {r(src)}',f'goto L{row["jump_target"]:04d}']
    if op == 113:return [f'if {r(dst)} then goto L{row["jump_target"]:04d} end']
    if op == 230:return [f'if not {r(dst)} then goto L{row["jump_target"]:04d} end']
    if op == 171:return [f'if ({r(dst)} ~= {r(src)}) == {"true" if c==1 else "false"} then goto L{row["jump_target"]:04d} end']
    if op == 120: # The exact compare direction is not verified.
        return [f'error("UNRESOLVED: VM compare+branch proto {pid}, instruction {pc}")']
    if op == 130:
        t=parsed_meta['scalar_table']; ref=t[src-1] if 1<=src<=len(t) else None
        if ref is None:return [f'error("UNRESOLVED: closure target proto {pid}, pc {pc}")']
        # Actual VM capture descriptors still need decoding.
        return [f'{r(dst)} = function(...) return proto_{ref}(nil, ...) end -- FIXME closure upvalue capture']
    if op == 47:
        if src==0:
            # Previous op determines the top register, not yet modeled.
            return [f'error("UNRESOLVED: variable-argument call proto {pid}, pc {pc}")']
        args=', '.join(r(i) for i in range(dst+1,dst+src))
        fun=f'{r(dst)}({args})'
        if c==0:
            return [f'do local pack = table.pack({fun}); for i=1,pack.n do registers[{dst}+i-1]=pack[i] end end',f'{r(dst)} = registers[{dst}] -- FIXME virtual register-top tracking']
        if c==1:return [fun]
        lhs=', '.join(r(i) for i in range(dst,dst+c-1))
        return [f'{lhs} = {fun}']
    if op==30:
        if src==0:return [f'error("UNRESOLVED: variable-return proto {pid}, pc {pc}")']
        args=', '.join(r(i) for i in range(dst,dst+src-1))
        return [f'return {args}' if args else 'return']
    if op==166:return [f'{r(i)} = nil' for i in range(dst,src+1)]
    if op==243:
        return [f'{r(dst)} = __env[{key_const(GLOBAL.get(str(src),str(src)))}]']
    if op==149:
        const,_=resolve_const(constants,pc,src)
        if const.startswith('CONSTANT_'):return [f'error("UNRESOLVED: environment property proto {pid}, pc {pc}")']
        return [f'{r(dst)} = __env[{const}]']
    if op==73:
        const,ok=resolve_const(constants,pc,src)
        if not ok:return [f'error("UNRESOLVED: print constant proto {pid}, pc {pc}")']
        return [f'{r(dst)} = __env["print"]',f'{r(c)} = {const}']
    if op in (64,181):
        code=code.replace('upvalues[','upvalues[')
    if op==13:
        const,ok=resolve_const(constants,pc,c)
        if not ok:return [f'error("UNRESOLVED: method name proto {pid}, pc {pc}")']
        return [f'{r(dst+1)} = {r(src)}',f'{r(dst)} = {r(src)}[{const}]']
    if op==81: code=code.replace('unwrap_slot_zero(','__unwrap(')
    if op in (88,122,39,192,207,56,158):
        code=re.sub(r'built_in_value\((\d+)\)',lambda m:'__env['+json.dumps(GLOBAL.get(m.group(1),m.group(1)))+']',code)
    code=code.replace('unwrap_slot_zero(','__unwrap(').replace('wrap(','__wrap(')
    # Some recovered handlers are symbolic, not real Lua semantics.
    if 'CONSTANT_' in code or 'UNRESOLVED_' in code:
        return [f'error("UNRESOLVED: constant or VM handler in proto {pid}, pc {pc}")']
    # This is an annotated, semantically unverified handler. Do not output a source-equivalence claim.
    return [part.strip() for part in code.split(';') if part.strip()]

def produce(input_dir, output_path, original=None):
    data=json.loads((input_dir/'vm_ir.json').read_text())
    manifest=json.loads((input_dir/'manifest.json').read_text())
    constants=json.loads((input_dir/'recovered_constants.json').read_text())
    protos={int(k):v for k,v in data.items()}
    phead={p['id']:p for p in manifest['prototypes']}
    # Parse scalar mapping from original lifted VM records, stored in sample reports only.
    structs={}
    if original is not None:
        from luau_vm_deobfuscator import unpack,parse_manifest,extract_prototypes,parse_prototype_header
        (meta,payload),_,_=unpack(Path(original).read_text(encoding='utf8'))
        binaries=extract_prototypes(parse_manifest(meta),payload)
        structs={str(pid):parse_prototype_header(buf,pid) for pid,buf in binaries.items()}
    elif (input_dir/'vm_structures.json').exists():
        structs=json.loads((input_dir/'vm_structures.json').read_text(encoding='utf8'))
    lines=['-- Static VM handler lifting (experimental): Lua 5.4 target, not original source.',
           '-- Generated without executing obfuscated input. Most compound handlers are UNVERIFIED.',
           '-- Do not deploy this translation as recovered original source.',
           'local __env = setmetatable({game=game, workspace=workspace, Instance=Instance, UDim2=UDim2, typeof=typeof}, {__index = _G})',
           'local function __wrap(x) return {[0] = x} end',
           'local function __unwrap(x) return x[0] end',
           'local '+', '.join('proto_'+str(p) for p in sorted(protos)), '']
    errs=[]
    for pid,d in sorted(protos.items()):
        rows=d['instructions']; con=constants[str(pid)]; cfg=edges(rows)
        by_pc={r['pc']:r for r in rows}
        max_reg=max([0]+[int(s[1:]) for r in rows for s in re.findall(r'\br\d+\b',r['semantic']['expression'])])
        var_names=', '.join('r'+str(i) for i in range(max_reg+1))
        lines += [f'proto_{pid} = function(upvalues, ...)',f'    -- {len(cfg["reachable"])} reachable instructions / {len(rows)} total',
                  '    upvalues = upvalues or {}',f'    local {var_names}', '    local registers = {}']
        if rows:
            lines.append(f'    goto L0000')
        for pc in cfg['reachable']:
            row=by_pc[pc]
            instr=convert(row,row['semantic'],pid,structs.get(str(pid),{}),con)
            name=row['semantic']['name']
            lines += [f'    ::L{pc:04d}:: -- {name}', '    do']
            for item in instr:
                if item.startswith('error("UNRESOLVED'):
                    errs.append({'prototype':pid,'pc':pc,'reason':item})
                lines.append('        '+item)
            # Jump fallthrough to the actual next decoded pc. If next skipped/dead,
            # insert explicit branch based on cfg (our list renders only reachable).
            if row['vm_opcode'] not in (247,203,30):
                if row['pc']+1 not in cfg['reachable'] and (row['pc']+1)<len(rows):
                    succ=cfg['successors'].get(pc,[])
                    for cand in succ:
                        if cand != row.get('jump_target'):
                            lines.append(f'        goto L{cand:04d}')
            lines.append('    end')
        lines+=['end','']
    lines += ['-- Program entry:', 'return proto_1(nil)']
    output_path.write_text('\n'.join(lines)+'\n')
    return {'instructions':sum(len(d['instructions']) for d in protos.values()),'errors':errs,'lines':len(lines),'file':str(output_path)}

if __name__=='__main__':
    a=argparse.ArgumentParser()
    a.add_argument('--input',type=Path,default=Path('/mnt/data/luau_vm_lifted_v2'))
    a.add_argument('-o','--output',type=Path,default=Path('devirtualized_control_flow.lua'))
    a.add_argument('--original',type=Path)
    args=a.parse_args();stats=produce(args.input,args.output,args.original)
    print(json.dumps(stats,indent=2)[:2000])
