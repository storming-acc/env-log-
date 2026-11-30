#!/usr/bin/env python3
"""Custom VM family static devirtualization; all outputs marked by verification level."""
import argparse,json,sys
from pathlib import Path
from luau_vm_fuller import main as decode_main
from source_emitter_v3 import produce

def main():
    p=argparse.ArgumentParser(description='Extract and analyze the known keyed Luau VM format (partial source recovery)')
    p.add_argument('input',type=Path)
    p.add_argument('-o','--output',type=Path,default=Path('recovered'))
    a=p.parse_args()
    ret=decode_main([str(a.input),'-o',str(a.output)])
    if ret != 0:return ret
    data=produce(a.output,a.output/'control_flow_lua54.lua',a.input)
    report=json.loads((a.output/'report.json').read_text())
    report['translated_lua54_file']='control_flow_lua54.lua'
    report['translated_lua54_verified_syntax']=False
    report['translated_lua54_semantic_equivalence']=False
    report['translation_unresolved_handlers']=len(data['errors'])
    report['translation_unresolved_sites']=[{'prototype':x['prototype'],'pc':x['pc']} for x in data['errors']]
    (a.output/'report_v3.json').write_text(json.dumps(report,indent=2)+'\n')
    print(f'[PARTIAL] {len(data["errors"])} unresolved sites; Lua translation is not proven equivalent to original')
    return 0
if __name__=='__main__':sys.exit(main())
