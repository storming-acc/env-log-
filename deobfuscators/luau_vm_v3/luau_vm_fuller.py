#!/usr/bin/env python3
"""Prototype-lifting/static-devirtualization CLI for the keyed Luau VM family.

Recovers real VM instructions, arguments, control-flow edges and encrypted constants.
Outputs a source-like analysis, not a claim that original Lua has been recovered.
"""
from __future__ import annotations
import argparse, hashlib, json, sys, os
from pathlib import Path
from luau_vm_deobfuscator import unpack,parse_manifest,extract_prototypes,parse_prototype_header,FormatError
from vm_devirtualizer import decode_instruction_header, decode_operands, decode_constant
from vm_codegen import render

def jdefault(value):
    if isinstance(value,bytes):return {'type':'bytes','hex':value.hex()}
    raise TypeError(str(type(value)))

def main(argv=None):
    p=argparse.ArgumentParser(description='Recover VM instructions/constants/CFG from the keyed Luau VM, without running Lua.')
    p.add_argument('input',type=Path)
    p.add_argument('-o','--output',type=Path,default=Path('vm_lift_output'))
    p.add_argument('--strict-source',action='store_true',help='exit code 3 unless faithful original Lua source reconstructed (not yet supported)')
    a=p.parse_args(argv)
    out=a.output
    try:
        (metadata,vm),params,outer=unpack(a.input.read_text(encoding='utf8'))
        manifest=parse_manifest(metadata); prototypes=extract_prototypes(manifest,vm)
        # Decode and verify everything before writing any output (transactional behavior).
        all_data={};con_by_proto={};files={};total_instr=0;total_cons=0
        for pid,b in sorted(prototypes.items()):
            header=parse_prototype_header(b,pid)
            decoded=decode_instruction_header(b,pid,header);decode_operands(b,decoded)
            if len(decoded['opcodes'])!=header['constant_pool_anchor']:
                raise FormatError(f'proto {pid}: incomplete instruction lift')
            constants=[]
            # Constants are re-keyed by instruction/selector; use only proven decodings.
            checked=set()
            for row in decoded['opcodes']:
                for k in [row['operands'].get('1'),row['operands'].get('2'),row['operands'].get('4')]:
                    if not isinstance(k,int) or not 1<=k<=len(header['records']):continue
                    for sel in range(1,5):
                        key=(k,row['pc'],sel)
                        if key in checked:continue
                        checked.add(key)
                        rec=decode_constant(b,decoded,k,row['pc'],sel)
                        if rec is not None:constants.append(rec)
            label, ir =render(decoded['opcodes'],pid,{'scalar_table':header['scalar_table']},constants,manifest['names'])
            files[pid]=label
            con_by_proto[str(pid)]=constants;all_data[str(pid)]=ir
            total_instr+=len(decoded['opcodes']);total_cons+=len(constants)
        out.mkdir(exist_ok=True,parents=True)
        (out/'vm_ir.json').write_text(json.dumps(all_data,indent=2,ensure_ascii=False,default=jdefault)+'\n',encoding='utf8')
        (out/'recovered_constants.json').write_text(json.dumps(con_by_proto,indent=2,ensure_ascii=False,default=jdefault)+'\n',encoding='utf8')
        (out/'manifest.json').write_text(json.dumps(manifest,indent=2,ensure_ascii=False)+'\n',encoding='utf8')
        decomp=out/'lifted_lua';decomp.mkdir(exist_ok=True)
        for pid,rendered in files.items():
            (decomp/f'proto_{pid:03d}.luau').write_text(rendered+'\n',encoding='utf8')
        (out/'lifted_lua_all.luau').write_text('\n\n'.join(files[k] for k in sorted(files))+'\n',encoding='utf8')
        reachable=[r for proto in all_data.values() for r in proto['instructions'] if r['reachable']]
        symbolic_constants=sum('CONSTANT_' in r['semantic']['expression'] for r in reachable)
        symbolic_builtins=sum('built_in_value(' in r['semantic']['expression'] for r in reachable)
        report={'status':'VERIFIED_VM_INSTRUCTION_DECODE_AND_SYMBOLIC_SEMANTIC_LIFT',
                'original_lua_recovered':False,'all_prototypes_verified':len(prototypes),
                'virtual_instructions':total_instr,'reachable_instructions':len(reachable),
                'symbolic_unresolved_constant_sites':symbolic_constants,
                'symbolic_unresolved_builtins_sites':symbolic_builtins,
                'validated_instruction_tags':total_instr,
                'validated_instruction_checksums':total_instr,'verified_constant_uses':total_cons,
                'unique_vm_opcodes':len({r['vm_opcode'] for proto in all_data.values() for r in proto['instructions']}),
                'unresolved_reachable_instructions':sum(len(v['unresolved_reachable']) for v in all_data.values()),
                'unreachable_instructions':sum(len(v['cfg']['unreachable']) for v in all_data.values()),
                'limitations':'This is a static VM decoder and symbolic instruction lifter. Handler expressions are partly symbolic; some constants and built-in values are unresolved, and semantic equivalence has not been runtime-tested. Full Lua/Luau source code, closures/upvalues and structured control flow have not been reconstructed. The .luau files are commented analyses, NOT runnable original source.'}
        (out/'report.json').write_text(json.dumps(report,indent=2)+'\n')
        print(f'[OK] {len(prototypes)} prototypes, {total_instr} decoded instructions (both integrity checks validated)')
        print(f'[OK] {total_cons} independently verified constant uses')
        print(f'[OK] annotated Luau, CFG and instruction-level JSON: {out.resolve()}')
        print(f'[PARTIAL] {report["unresolved_reachable_instructions"]} handler forms unsupported; {symbolic_constants} symbolic constant uses, {symbolic_builtins} symbolic built-in uses remain')
        print('STATUS: source-like devirtualization; not faithful original Lua source')
        return 3 if a.strict_source else 0
    except (FormatError,ValueError,IndexError,ZeroDivisionError,OverflowError) as ex:
        print(f'[FAIL] Unsupported format or integrity mismatch: {ex}',file=sys.stderr);return 2
if __name__=='__main__':sys.exit(main())
