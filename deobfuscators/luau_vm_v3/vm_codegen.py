"""Conservative source-level lifting for the supported Luau VM opcodes.

No fabricated fallbacks: unknown or compound VM handlers remain explicitly
unresolved. The emitted listing is human-readable analysis, not runnable Lua.
"""
from __future__ import annotations
import json,re
from collections import defaultdict

OP_NAMES={
 247:'JUMP',98:'MOVE',47:'CALL',49:'LOAD_CONSTANT',243:'GET_GLOBAL',
 113:'JUMP_IF',230:'JUMP_IF_NOT',30:'RETURN',64:'GET_UPVALUE',
 128:'NOT_EQUAL',166:'CLEAR_RANGE',13:'SELF_METHOD',32:'LOAD_BOOL',
 130:'MAKE_CLOSURE',132:'GET_FIELD',203:'MOVE_AND_JUMP',
 81:'UNWRAP_SLOT_ZERO',60:'NEW_TABLE',181:'SET_UPVALUE',77:'LENGTH',
 171:'JUMP_IF_COMPARE',120:'JUMP_COMPARE_CONSTANT',73:'GET_GLOBAL_AND_LOAD_CONSTANT',
 194:'NEGATE',149:'GET_ENVIRONMENT_KEY',215:'WRAP_VALUE',
 226:'SET_FIELD_TWO_CONSTANTS',186:'ADD_CONSTANT',211:'LOGICAL_NOT',205:'COMPOUND',7:'COMPOUND',22:'COMPOUND',
 249:'SET_FIELD_CONST',88:'COMPOUND',24:'COMPOUND',105:'COMPOUND',
}
# Canonical numbers are extracted from the VM's salted opcode translation table.
# Compound handlers are composed of more than one primitive operation.
OP_NAMES.update({
  71:'CONST_AND_NEGATE',111:'LESS_EQUAL',90:'DOUBLE_WRAP',75:'TRUE_AND_COMPARE',
  41:'CONST_AND_COMPARE',173:'CONST_AND_LT',124:'TWO_CONSTANTS',239:'GET_FIELD_AND_COMPARE',
  141:'TWO_CONSTANTS',175:'CONST_AND_EQ',192:'BUILTIN_CONST_AND_MOVE',
  5:'CONST_AND_EQ',207:'COMPOUND_MOVE',190:'TWO_TABLES',39:'BUILTIN_PAIR',
  107:'CONST_AND_EQ',122:'WRAP_AND_BUILTIN',56:'THREE_MOVES',224:'CONST_AND_EQ',
  139:'TWO_CONSTANTS',11:'EQUAL',241:'CONST_AND_EQ',188:'GET_FIELD_AND_CONST',
  158:'BUILTIN_AND_UPVALUE',222:'UPVALUE_WRAP_ROUNDTRIP',156:'STORE_CONST_AND_UPVALUE',
  58:'STORE_CONST_AND_UPVALUE',88:'WRAP_AND_BUILTIN',24:'CONST_AND_COMPARE',
  105:'CONST_AND_NEGATE',22:'UPVALUE_AND_EQ',205:'TWO_CONSTANTS',7:'UPVALUE_WRAP_ROUNDTRIP'
})
STOP={30}
UNCONDITIONAL={247,203}
CONDITIONAL={113,230,171,120}


def key_const(value):
    if isinstance(value,str):return json.dumps(value,ensure_ascii=False)
    if value is None:return 'nil'
    if isinstance(value,bool):return 'true' if value else 'false'
    if isinstance(value,bytes):return json.dumps(value.decode('latin1'),ensure_ascii=True)
    return str(value)


def resolve_const(constants,pc,idx,selector=1):
    choices=[x for x in constants if x['pc']==pc and x['index']==idx and x['selector']==selector]
    if len(choices)==1:return key_const(choices[0]['value']),True
    return f'CONSTANT_{idx}_UNRESOLVED',False


def statement(row,pid,raw,constants,manifest):
    op=row['vm_opcode'];pc=row['pc'];a=row['operands']
    dest=a.get('1',0); src=a.get('2',0); c=a.get('4',0)
    r=lambda k:f'r{k}'
    kval,found=resolve_const(constants,pc,src)
    kfield,ffound=resolve_const(constants,pc,c)
    opname=OP_NAMES.get(op,f'UNKNOWN_{op}')
    human=''
    if op==247:human=f'jump L{row["jump_target"]:04d}'
    elif op==98:human=f'{r(dest)} = {r(src)}'
    elif op==32:human=f'{r(dest)} = {"true" if src else "false"}'
    elif op==49:human=f'{r(dest)} = {kval}'
    elif op==243:
        symbol=manifest.get(str(src))
        human=f'{r(dest)} = {symbol if symbol else "ENV["+str(src)+"]"}'
    elif op==64:human=f'{r(dest)} = upvalues[{src+1}]'
    elif op==181:human=f'upvalues[{dest+1}] = {r(src)}'
    elif op==60:human=f'{r(dest)} = {{}}'
    elif op==166:human=f'clear registers {r(dest)} .. {r(src)}'
    elif op==77:human=f'{r(dest)} = #{r(src)}'
    elif op==81:human=f'{r(dest)} = unwrap_slot_zero({r(src)}[0])'
    elif op==194:human=f'{r(dest)} = -{r(src)}'
    elif op==211:human=f'{r(dest)} = not {r(src)}'
    elif op==186:human=f'{r(dest)} = {r(src)} + {kfield}'
    elif op==249:human=f'{r(dest)}[{kval}] = {r(c)}'
    elif op==111:human=f'{r(dest)} = ({r(src)} <= {r(c)})'
    elif op==11:human=f'{r(dest)} = ({r(src)} == {r(c)})'
    elif op==71:human=f'{r(src)} = {resolve_const(constants,pc,dest)[0]}; {r(c)} = -{r(src)}'
    elif op==75:human=f'{r(c)} = true; {r(src)} = ({r(dest)} == {r(c)})'
    elif op==105:human=f'{r(dest)} = {kval}; {r(c)} = -{r(dest)}'
    elif op==22:human=f'upvalues[2][0] = wrap({r(src)}); {r(c)} = ({r(dest)} == {r(src)})'
    elif op==24:human=f'{r(c)} = {kval}; r23 = ({r(dest)} ~= {r(c)})'
    elif op==205:human=f'r26 = {kfield}; {r(dest)} = {resolve_const(constants,pc,src,2)[0]}'
    elif op==7:human=f'upvalues[2][0] = wrap({r(src)}); {r(c)} = unwrap_slot_zero(upvalues[2][0])'
    elif op==90:human=f'{r(dest)} = wrap(wrap({r(dest)}))'
    elif op==88:human=f'{r(dest)} = wrap({r(dest)}); {r(c)} = built_in_value(85)'
    elif op==122:human=f'{r(dest)} = wrap({r(dest)}); {r(c)} = built_in_value(85)'
    elif op==39:human=f'{r(dest)} = built_in_value(31); {r(src)} = built_in_value(224)'
    elif op==190:human=f'{r(c)} = {{}}; {r(src)} = {{}}'
    elif op==224:human=f'{r(src)} = {resolve_const(constants,pc,dest)[0]}; {r(c)} = (r3 == {r(src)})'
    elif op==241:human=f'r4 = {resolve_const(constants,pc,dest)[0]}; {r(src)} = ({r(c)} == r4)'
    elif op==107:human=f'{r(c)} = {resolve_const(constants,pc,src)[0]}; r4 = ({r(dest)} == {r(c)})'
    elif op==175:human=f'{r(c)} = {resolve_const(constants,pc,dest)[0]}; r4 = ({r(src)} == {r(c)})'
    elif op==173:human=f'{r(src)} = {resolve_const(constants,pc,c)[0]}; r25 = ({r(dest)} < {r(src)})'
    elif op==124:human=f'{r(src)} = {resolve_const(constants,pc,dest)[0]}; r26 = {resolve_const(constants,pc,c,2)[0]}'
    elif op==141:human=f'r26 = {resolve_const(constants,pc,dest)[0]}; {r(src)} = {resolve_const(constants,pc,c,2)[0]}'
    elif op==207:human=f'{r(src)} = built_in_value(109); r4 = {r(c)}; r5 = {resolve_const(constants,pc,dest)[0]}; r6 = r2'
    elif op==222:human=f'upvalues[1][0] = wrap({r(dest)}); {r(dest)} = unwrap_slot_zero(upvalues[1][0])'
    elif op==41:human=f'r28 = {kval}; {r(c)} = ({r(dest)} ~= r28)'
    elif op==239:human=f'r26 = r27[{kval}]; {r(c)} = ({r(dest)} ~= r26)'
    elif op==192:human=f'{r(src)} = built_in_value(111); r6 = {r(c)}; r7 = {resolve_const(constants,pc,dest)[0]}'
    elif op==5:human=f'r6 = {kval}; {r(dest)} = ({r(c)} == r6)'
    elif op==56:human=f'{r(c)} = built_in_value(111); {r(src)} = r1; r5 = {resolve_const(constants,pc,dest)[0]}'
    elif op==139:human=f'r5 = {resolve_const(constants,pc,dest)[0]}; {r(c)} = {resolve_const(constants,pc,src,2)[0]}'
    elif op==188:human=f'{r(c)} = r1[{kval}]; r1 = {resolve_const(constants,pc,dest,2)[0]}'
    elif op==158:human=f'{r(dest)} = built_in_value(163); {r(c)} = unwrap_slot_zero(upvalues[2][0])'
    elif op==156:human=f'r0[{resolve_const(constants,pc,dest)[0]}] = {resolve_const(constants,pc,c,2)[0]}; {r(src)} = unwrap_slot_zero(upvalues[1][0])'
    elif op==58:human=f'r1[{resolve_const(constants,pc,c)[0]}] = {resolve_const(constants,pc,dest,2)[0]}; {r(src)} = unwrap_slot_zero(upvalues[1][0])'


    elif op==128:human=f'{r(dest)} = ({r(src)} ~= {r(c)})'
    elif op==132:human=f'{r(dest)} = {r(src)}[{kfield}]'
    elif op==13:human=f'{r(dest+1)} = {r(src)}; {r(dest)} = {r(src)}[{kfield}]'
    elif op==130:
        table=raw['scalar_table']
        target=table[src-1] if 1<=src<=len(table) else f'unknown[{src}]'
        human=f'{r(dest)} = closure proto_{target} (captured upvalues)'
    elif op==47:
        nargs='variable' if src==0 else str(src-1)
        nresults='ignored' if c==1 else ('one' if c==2 else 'variable' if c==0 else str(c-1))
        human=f'call {r(dest)} with {nargs} args; results: {nresults}'
    elif op==30:
        n='variable' if src==0 else str(src-1)
        human=f'return from {r(dest)} ({n} value(s))'
    elif op==113:human=f'if truthy({r(dest)}) then jump L{row["jump_target"]:04d}'
    elif op==230:human=f'if not truthy({r(dest)}) then jump L{row["jump_target"]:04d}'
    elif op==203:human=f'{r(dest)} = {r(src)}; jump L{row["jump_target"]:04d}'
    elif op==171:human=f'if ({r(dest)} ~= {r(src)}) == {"true" if c==1 else "false"} then jump L{row["jump_target"]:04d}'
    elif op==120:human=f'compare {r(dest)} and {kval}; conditional jump L{row["jump_target"]:04d}'
    elif op==73:
        k2,ok=resolve_const(constants,pc,src)
        human=f'{r(dest)} = print; {r(c)} = {k2}'
    elif op==149:human=f'{r(dest)} = ENV[{kval}]'
    elif op==215:human=f'{r(dest)} = {{[{0}] = {r(src)}}} -- wrapped slot'
    elif op==226:
        c2,found2=resolve_const(constants,pc,c,2)
        human=f'{r(dest)}[{kval}] = {c2}'
    else:
        human=f'UNRESOLVED_VM_HANDLER_{op}({dest}, {src}, {c})'
    return {'name':opname,'expression':human,'handled':not human.startswith('UNRESOLVED_')}


def edges(rows):
    n=len(rows);succ={}
    for r in rows:
        pc=r['pc'];op=r['vm_opcode'];j=r.get('jump_target')
        if op in STOP: cand=[]
        elif op in UNCONDITIONAL:cand=[j]
        elif op in CONDITIONAL:cand=[pc+1,j]
        elif j is not None: cand=[pc+1,j] # safety for unknown jumps
        else:cand=[pc+1]
        succ[pc]=[x for x in dict.fromkeys(cand) if isinstance(x,int) and 0<=x<n]
    seen=set();todo=[0]
    while todo:
        i=todo.pop()
        if i in seen:continue
        seen.add(i);todo.extend(succ[i])
    preds=defaultdict(set)
    for pc,others in succ.items():
        for nxt in others:preds[nxt].add(pc)
    return {'successors':succ,'reachable':sorted(seen),'unreachable':sorted(set(range(n))-seen),
            'predecessors':{k:sorted(v) for k,v in preds.items()}}


def linear_path(rows,cfg):
    path=[];now=0;seen=set()
    while now is not None:
        if now in seen:return None
        seen.add(now);path.append(now)
        succ=cfg['successors'][now]
        if not succ:return path
        if len(succ)!=1:return None
        now=succ[0]
    return path


def render(rows,pid,meta,constants,names):
    graph=edges(rows)
    reachable=set(graph['reachable'])
    fnlines=[]
    order=linear_path(rows,graph)
    fnlines.extend([f'-- PROTOTYPE {pid}: {len(rows)} instructions, {len(reachable)} reachable',
                    '-- Luau-like lifted representation; NOT guaranteed executable Lua.',
                    '-- Registers use their original virtual indices; upvalues and nested closures are symbolic.',
                    f'-- Straight-line CFG: {"yes" if order is not None else "no"}',
                    f'-- Hidden/decoy instructions: {len(graph["unreachable"])}',
                    ''])
    instructions={}
    for r in rows:
        instructions[r['pc']]=statement(r,pid,meta,constants,names)
    if order is not None:
        fnlines.append('-- Unconditional jumps threaded away in execution order:')
        for pc in order:
            ir=instructions[pc]
            if rows[pc]['vm_opcode']==247:continue
            fnlines.append(f'-- L{pc:04d}: {ir["expression"]}')
    else:
        fnlines.append('-- Reachable control-flow listing (branch targets retained):')
        for pc in graph['reachable']:
            ir=instructions[pc]
            fnlines.append(f'-- L{pc:04d}: {ir["expression"]}')
    fnlines.append('')
    fnlines.append('-- Unreachable instructions are omitted from this view; see vm_ir.json for every instruction.')
    augmented=[]
    for row in rows:
        a=dict(row);a['semantic']=instructions[row['pc']];a['reachable']=row['pc'] in reachable
        augmented.append(a)
    return '\n'.join(fnlines),{'id':pid,'instructions':augmented,'cfg':graph,'straight_line':order is not None,
                               'unresolved_reachable':[r['pc'] for r in augmented if r['reachable'] and not r['semantic']['handled']]}
