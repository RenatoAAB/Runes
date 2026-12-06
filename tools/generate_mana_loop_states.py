"""Offline mature-loop quadratures; requires Python + NumPy, never runs in-game.

1. Godot --headless --path PROJECT --script res://tools/mana_loop_bank_tool.gd -- enumerate domains.json
2. python tools/generate_mana_loop_states.py domains.json basis.json
3. Godot ... --script res://tools/mana_loop_bank_tool.gd -- pack basis.json

Uses the current discrete solver, including each PackedFloat32Array write.
Fails closed if the final period has not converged. JSON is intermediate only;
the exported game preloads the compressed Godot Resource.
"""
from pathlib import Path
import json,sys,math,hashlib
import numpy as np

def generate(source):
    p=source['parameters'];dt=p['dt'];period=round(p['period']/dt)
    assert period%4==0 and abs(period*dt-p['period'])<1e-10
    result={'parameters':p,'states':{},'coverage':source['coverage'],'validation':{}}
    for key,data in source['states'].items():
        active=np.array(data['active']);neighbors=np.array(data['neighbors']).reshape(-1,4)[active]
        indices=np.array(data['drive_indices']);weights=np.array(data['drive_weights'],dtype=np.float32).astype(np.float64)
        h=np.zeros(data['size'],dtype=np.float32);v=h.copy()
        coefficient=p['speed']**2/p['dx']**2*dt;decay=math.exp(-p['damping']*dt)
        gain=min(2,math.sqrt(9/data['cells']))
        def step(tick):
            forcing=p['drive']*gain*math.sin(2*math.pi*(tick%period)/period)*dt
            v[indices]=v[indices].astype(np.float64)+forcing*weights
            hd=h.astype(np.float64)
            lap=hd[neighbors[:,0]]+hd[neighbors[:,1]]+hd[neighbors[:,2]]+hd[neighbors[:,3]]-4*hd[active]
            v[active]=(v[active].astype(np.float64)+coefficient*lap)*decay
            h[active]=hd[active]+v[active].astype(np.float64)*dt
        # 80 periods =128s offline. No synchronous runtime prewarming.
        for tick in range(80*period):step(tick)
        h0=h.copy();v0=v.copy();hq=vq=None
        for tick in range(period):
            step(tick)
            if tick+1==period//4:hq=h.copy();vq=v.copy()
        error_h=float(np.max(np.abs(h-h0)));error_v=float(np.max(np.abs(v-v0)))
        assert error_h<2e-5 and error_v<2e-5,(key,error_h,error_v)
        result['states'][key]={'h_cos':h0.tolist(),'h_sin':hq.tolist(),'v_cos':v0.tolist(),'v_sin':vq.tolist()}
        result['validation'][key]={'endpoint_height_max_error':error_h,'endpoint_velocity_max_error':error_v,'offline_cycles':80,'samples':len(active)}
    return result

if __name__=='__main__':
    src=Path(sys.argv[1]);output=generate(json.loads(src.read_text()))
    output['enumeration_sha256']=hashlib.sha256(src.read_bytes()).hexdigest()
    Path(sys.argv[2]).write_text(json.dumps(output,separators=(',',':')))
    print(json.dumps({'states':len(output['states']),'coverage':len(output['coverage']),'max_height_error':max(x['endpoint_height_max_error'] for x in output['validation'].values()),'max_velocity_error':max(x['endpoint_velocity_max_error'] for x in output['validation'].values())}))
