#!/usr/bin/env python3
"""Regression checks for the Luau VM statically recovered from a sample file.

Never executes the Lua being analyzed.
"""
from __future__ import annotations
import sys, hashlib, json, tempfile
from pathlib import Path
from luau_vm_deobfuscator import unpack, parse_manifest, extract_prototypes, parse_prototype_header, FormatError
from vm_devirtualizer import decode_instruction_header, decode_operands, decode_constant
from vm_codegen import render
from luau_vm_fuller import main


def fingerprint(path:Path):
    (meta,package),_,_=unpack(path.read_text(encoding='utf8'))
    directory=parse_manifest(meta)
    blobs=extract_prototypes(directory,package)
    result=[]
    for pid,blob in sorted(blobs.items()):
        header=parse_prototype_header(blob,pid)
        data=decode_instruction_header(blob,pid,header)
        decode_operands(blob,data)
        assert len(data['opcodes']) == header['actual_instruction_count'], (pid,len(data['opcodes']))
        assert all(x['checksum_tag']['match'] and x['bytes_checksum']['match'] for x in data['opcodes'])
        result.append((pid,[(x['vm_opcode'],x['operands'],x.get('jump_target')) for x in data['opcodes']]))
    return meta,package,directory,result


def run(sample:Path, renamed:Path|None=None):
    meta,package,directory,result=fingerprint(sample)
    assert len(meta)==630,(len(meta), 'manifest changed')
    assert len(package)==55901,(len(package), 'VM package changed')
    assert len(result)==10,(len(result), 'prototypes changed')
    assert sum(len(x[1]) for x in result)==1445
    assert 'print' in directory['names'].values()
    assert result[0][0]==1
    # Known constant in the sample, authenticated through 2 per-record checksums.
    blobs=extract_prototypes(directory,package)
    proto=blobs[1]
    h=parse_prototype_header(proto,1)
    dec=decode_instruction_header(proto,1,h)
    decode_operands(proto,dec)
    constants=[]
    for instr in dec['opcodes']:
        for idx in instr['operands'].values():
            if type(idx)!=int or not 1<=idx<=len(h['records']):continue
            for sel in (1,2,3,4):
                c=decode_constant(proto,dec,idx,instr['pc'],sel)
                if c:constants.append(c)
    assert any(c['value']=='poop shitkryptic' for c in constants)
    output,ir=render(dec['opcodes'],1,{'scalar_table':h['scalar_table']},constants,directory['names'])
    assert ir['straight_line'] and len(ir['unresolved_reachable'])==0
    assert 'poop shitkryptic' in output
    # The source text's keyed container should not allow silent payload corruption.
    damaged=sample.read_text('utf8')
    damaged=damaged[:-50]+'X'+damaged[-49:]
    try:unpack(damaged)
    except FormatError:pass
    else:raise AssertionError('modified sample was not rejected')
    with tempfile.TemporaryDirectory() as t:
        out=Path(t)/'out'
        assert main([str(sample),'-o',str(out)])==0
        report=json.loads((out/'report.json').read_text('utf8'))
        assert report['virtual_instructions']==1445
        assert report['validated_instruction_checksums']==1445
        assert report['original_lua_recovered'] is False
        assert report['unresolved_reachable_instructions']==0
        assert report['symbolic_unresolved_constant_sites']==4
        assert report['symbolic_unresolved_builtins_sites']==7
        assert len((out/'lifted_lua_all.luau').read_text('utf8'))>10000
        assert main([str(sample),'-o',str(Path(t)/'strict'),'--strict-source'])==3
        if renamed is not None:
            result2=fingerprint(renamed)
            assert result2[0]==meta and result2[1]==package
            assert result2[3]==result
            other=Path(t)/'renamed'
            assert main([str(renamed),'-o',str(other)])==0
            for f in ('vm_ir.json','recovered_constants.json','manifest.json','lifted_lua_all.luau'):
                assert hashlib.sha256((out/f).read_bytes()).digest()==hashlib.sha256((other/f).read_bytes()).digest(),f
    print('PASS: 10 prototypes / 1,445 integrity-authenticated instructions; semantic lift, constants, CFG, tamper, strict mode, and optional renamed loader')

if __name__=='__main__':
    if len(sys.argv) not in (2,3):
        raise SystemExit('Usage: python selftest_devirtualizer.py sample.lua [renamed_sample.lua]')
    run(Path(sys.argv[1]),Path(sys.argv[2]) if len(sys.argv)>2 else None)
