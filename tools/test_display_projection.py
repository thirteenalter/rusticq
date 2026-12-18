"""Projection layouts and verified rollback contracts without a compositor."""
import importlib.util
import json
from pathlib import Path
import subprocess
import unittest

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('display_projection',ROOT/'scripts/rustiq-display.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)

def screens():
    return [dict(name=name,width=1920,height=1080,scale=1,x=i*1920,y=0,mode='1920x1080@60') for i,name in enumerate(['eDP-1','DP-1','HDMI-A-1'])]

class Projection(unittest.TestCase):
    def test_native_preset_javascript(self):
        source=(ROOT/'components/DisplayModes.js').read_text().replace('.pragma library','')
        program=source+'\nconst assert=require("node:assert/strict");\nconst screens='+json.dumps(screens())+''';
const mirror=project(screens,'duplicate','DP-1');
assert.equal(mirror.find(d=>d.name==='DP-1').mirror,'');
assert(mirror.filter(d=>d.name!=='DP-1').every(d=>d.mirror==='DP-1' && d.enabled));
const only=project(screens,'only','HDMI-A-1');
assert.equal(only.filter(d=>d.enabled).length,1);
assert(only[2].enabled);
const extended=project(only,'extend','eDP-1');
assert(extended.every(d=>d.enabled && !d.mirror));
assert.deepEqual(extended.map(d=>d.x),[0,1920,3840]);
assert.equal(screens[0].enabled,undefined);
assert.throws(()=>project(screens,'duplicate','unknown'));
assert.throws(()=>project(screens,'evil','DP-1'));
'''
        result=subprocess.run(['node','-e',program],capture_output=True,text=True,timeout=10)
        self.assertEqual(result.returncode,0,result.stderr)
    def test_duplicate_accepts_overlap_only_for_mirrors(self):
        rows=screens()
        for row in rows[1:]:row.update(mirror='eDP-1',x=0)
        valid=m.validate(rows)
        self.assertIn('mirror = "eDP-1"',m.make_lua(valid))
        self.assertIn(',mirror,eDP-1',m.make_keyword_specs(valid)[1])
        rows[1]['mirror']=''
        with self.assertRaisesRegex(ValueError,'overlap'):m.validate(rows)
    def test_all_off_self_mirror_chains_and_injection_are_rejected(self):
        for change in ('all-off','self','chain','injection','disabled-target'):
            rows=screens()
            if change=='all-off':
                for row in rows:row['enabled']=False
            elif change=='self':rows[0]['mirror']='eDP-1'
            elif change=='chain':rows[1]['mirror']='eDP-1';rows[2]['mirror']='DP-1'
            elif change=='injection':rows[1]['mirror']='eDP-1;exec evil'
            else:rows[0]['enabled']=False;rows[1]['mirror']='eDP-1'
            with self.subTest(change=change),self.assertRaises(ValueError):m.validate(rows)
    def test_destination_enabled_before_old_outputs_disabled(self):
        rows=screens()
        for row in rows:row['enabled']=row['name']=='HDMI-A-1'
        valid=m.validate(rows)
        specs=m.make_keyword_specs(valid)
        self.assertTrue(specs[0].startswith('HDMI-A-1,1920'))
        self.assertEqual(specs[1],'eDP-1,disable')
        self.assertIn('disabled = false',m.make_lua(valid).splitlines()[0])
    def test_readback_verifies_disable_and_mirror(self):
        rows=screens();rows[1]['enabled']=False;rows[2]['mirror']='eDP-1'
        target=m.validate(rows)
        actual={r['name']:dict(r,refreshRate=60,disabled=not r.get('enabled',True),mirrorOf=r.get('mirror','')) for r in rows}
        self.assertEqual(m.mismatches_for(target,actual),[])
        actual['DP-1']['disabled']=False
        self.assertTrue(m.mismatches_for(target,actual))
        actual['DP-1']['disabled']=True;actual['HDMI-A-1']['mirrorOf']=''
        self.assertTrue(m.mismatches_for(target,actual))
    def test_display_rotation_is_preserved_and_verified(self):
        rows=screens();rows[0]['transform']=1
        valid=m.validate(rows)
        self.assertEqual(m.logical_size(valid[0]),(1080,1920))
        self.assertIn('transform = 1',m.make_lua(valid))
        self.assertIn(',transform,1',m.make_keyword_specs(valid)[0])
        actual={r['name']:dict(r,refreshRate=60) for r in rows}
        self.assertEqual(m.mismatches_for(valid,actual),[])
        actual['eDP-1']['transform']=0
        self.assertTrue(m.mismatches_for(valid,actual))
    def test_snapshot_includes_disabled_and_numeric_mirror_target(self):
        raw=[dict(r,id=i,disabled=i==1,mirrorOf=0 if i==2 else -1) for i,r in enumerate(screens())]
        rows=m.from_active(raw)
        self.assertEqual(len(rows),3)
        self.assertFalse(rows[1]['enabled'])
        self.assertEqual(rows[2]['mirror'],'eDP-1')
        self.assertEqual(m.validate(rows)[2]['mirror'],'eDP-1')

if __name__=='__main__':unittest.main()
