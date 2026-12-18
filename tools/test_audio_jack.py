"""Offline HDA transactions, classification, validation and rollback."""
import importlib.util
import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('jack',ROOT/'scripts/rusticq-audio-jack.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)

class AudioJack(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup)
        self.base=Path(self.temp.name);self.codec=self.base/'sys/hwC7D2';self.codec.mkdir(parents=True)
        self.profile=dict(codec='a'*64,pin='0x19',config='0x03a19020',hint='no')
        self.original={key:'' for key in m.FIELDS};self.original['hints']='auto_mute = yes'
        for key,value in self.original.items():(self.codec/key).write_text(value)
        self.hardware=dict(id='a'*64,target='hwC7D2',supported=True,pins={'0x19':'0x411111f0'},inputPins=['0x19'])
        for name,value in [('SYS',self.base/'sys'),('RUN',self.base/'run')]:
            p=patch.object(m,name,value);p.start();self.addCleanup(p.stop)
        p=patch.object(m,'discover',return_value=[self.hardware]);p.start();self.addCleanup(p.stop)
        p=patch.object(m,"prepare_journal",side_effect=lambda:m.RUN.mkdir(mode=0o700,exist_ok=True));p.start();self.addCleanup(p.stop)
        p=patch.object(m,"verify_effective");p.start();self.addCleanup(p.stop)
        self.state=dict(self.original)
        p=patch.object(m,'snapshot',side_effect=lambda path:dict(self.state));p.start();self.addCleanup(p.stop)
        p=patch.object(m,'replace_state',side_effect=self.replace);p.start();self.addCleanup(p.stop)
    def replace(self,path,state):self.state=dict(state)
    def test_apply_restore_preserves_other_changes(self):
        self.assertTrue(m.transact('apply',self.profile)['applied'])
        self.state['hints']+='\nauto_mic = no'
        self.state['user_pin_configs']+='\n0x18 0x03a19020'
        self.assertFalse(m.transact('restore',self.profile)['applied'])
        self.assertNotIn(0x19,m.pins(self.state['user_pin_configs']))
        self.assertIn(0x18,m.pins(self.state['user_pin_configs']))
        self.assertEqual(m.hints(self.state['hints']),{'auto_mute':'yes','auto_mic':'no'})
    def test_conflicting_external_override_is_not_overwritten(self):
        m.transact('apply',self.profile);self.state['hints']='jack_detect = yes'
        with self.assertRaisesRegex(ValueError,'externally'):m.transact('restore',self.profile)
    def test_explicit_reapply_repairs_reset_pin_hint_preserving_original_backup(self):
        m.transact('apply',self.profile)
        self.state['user_pin_configs']='0x18 0x03a19020'
        self.state['hints']='auto_mute = yes\nauto_mic = no'
        self.assertTrue(m.transact('apply',self.profile)['applied'])
        self.assertEqual(m.pins(self.state['user_pin_configs'])[0x19],int(self.profile['config'],16))
        m.transact('restore',self.profile)
        self.assertNotIn(0x19,m.pins(self.state['user_pin_configs']))
        self.assertIn(0x18,m.pins(self.state['user_pin_configs']))
        self.assertEqual(m.hints(self.state['hints']),{'auto_mute':'yes','auto_mic':'no'})
    def test_restore_accepts_equivalent_boolean_hint_spellings(self):
        m.transact('apply',self.profile)
        self.state['hints']='jack_detect = false\nauto_mute = yes'
        self.assertFalse(m.transact('restore',self.profile)['applied'])
    def test_failed_reapply_does_not_discard_original_journal(self):
        m.transact('apply',self.profile)
        self.state=dict(self.original)
        calls=[]
        def fail_once(path,state):
            calls.append(state)
            if len(calls)==1:raise OSError('busy')
            self.state=dict(state)
        with patch.object(m,'replace_state',side_effect=fail_once):
            with self.assertRaises(RuntimeError):m.transact('apply',self.profile)
        self.assertTrue((m.RUN/('a'*64+'.json')).exists())
    def test_restore_after_reset_recognizes_original_owned_fields(self):
        m.transact('apply',self.profile)
        self.state=dict(self.original)
        self.state['user_pin_configs']='0x18 0x03a19020'
        self.assertFalse(m.transact('restore',self.profile)['applied'])
        self.assertIn(0x18,m.pins(self.state['user_pin_configs']))
        self.assertFalse((m.RUN/('a'*64+'.json')).exists())
    def test_old_installed_helper_is_detected(self):
        helper=self.base/'installed-helper';helper.write_text('old version')
        with patch.object(m,'HELPER',helper),patch.object(m,'trusted_helper',return_value=True):
            self.assertFalse(m.helper_current())
            helper.write_bytes(Path(m.__file__).read_bytes())
            self.assertTrue(m.helper_current())
    def test_failed_apply_rolls_back(self):
        calls=[]
        def write(path,state):
            calls.append(state)
            if len(calls)==1:raise OSError('device busy')
            self.state=dict(state)
        with patch.object(m,'replace_state',side_effect=write):
            with self.assertRaisesRegex(RuntimeError,'previous settings restored'):m.transact('apply',self.profile)
        self.assertEqual(self.state,self.original)
    def test_busy_before_mutation_is_not_reported_as_failed_rollback(self):
        with patch.object(m,'replace_state',side_effect=m.NoHardwareChange('Codec busy')):
            with self.assertRaisesRegex(m.NoHardwareChange,'Codec busy'):m.transact('apply',self.profile)
        self.assertFalse((m.RUN/('a'*64+'.json')).exists())
        self.assertEqual(self.state,self.original)
    def test_rollback_failure_is_explicit(self):
        with patch.object(m,'replace_state',side_effect=OSError('busy')):
            with self.assertRaisesRegex(RuntimeError,'ROLLBACK FAILED'):m.transact('apply',self.profile)
    def test_effective_readback_failure_rolls_back(self):
        with patch.object(m,'verify_effective',side_effect=RuntimeError('effective pin mismatch')):
            with self.assertRaisesRegex(RuntimeError,'previous settings restored'):m.transact('apply',self.profile)
        self.assertEqual(self.state,self.original)
    def test_no_profile_no_restore_mutation(self):
        self.assertFalse(m.transact('restore',self.profile)['applied']);self.assertEqual(self.state,self.original)
    def test_validation_rejects_wrong_device_pin_configuration_and_commands(self):
        for key,value in [('codec','../codec'),('codec','b'*64),('pin','0x18'),('config','0x411111f0'),('config','0x03a19020;id'),('hint','no\nmodel=evil')]:
            with self.subTest(key=key,value=value),self.assertRaises(ValueError):m.validate(dict(self.profile,**{key:value}),[self.hardware])
        with self.assertRaises(ValueError):m.validate(dict(self.profile,path='/etc/passwd'),[self.hardware])
        with self.assertRaises(ValueError):m.validate(self.profile,[dict(self.hardware,inputPins=[])])
    def test_classification_does_not_infer_jack_from_source_existence(self):
        for device,expected in [({'active_port':'analog-output-headphones'},'headphone'),({'active_port':'analog-output-speaker'},'speaker'),({'name':'alsa.hdmi'},'hdmi'),({'properties':{'device.bus':'usb'}},'usb'),({'properties':{'device.bus':'bluetooth'}},'bluetooth'),({},'audio')]:self.assertEqual(m.classify(device),expected)
    def test_direct_profile_is_specific_to_supported_alc897_hardware(self):
        codec=dict(self.hardware,vendor='0x10ec0897',subsystem='0x10431603',microphonePins=['0x19'])
        self.assertEqual(m.known_microphone_profile(codec),self.profile)
        for changes in ({'vendor':'0x1002aa01'},{'subsystem':'0x00000000'},{'microphonePins':[]},{'supported':False}):
            with self.subTest(changes=changes):self.assertIsNone(m.known_microphone_profile(dict(codec,**changes)))
    def test_install_uses_native_install_with_fixed_root_destinations(self):
        with patch.object(m.subprocess,'run') as run,patch.object(m,'trusted_helper',return_value=True):
            m.install_helper()
        commands=[call.args[0] for call in run.call_args_list]
        self.assertEqual(len(commands),2)
        for command in commands:
            self.assertEqual(command[:2],['pkexec','/usr/bin/install'])
            self.assertIn('--',command)
            self.assertNotIn('shell',command)
        self.assertEqual(commands[0][-1],'/usr/libexec/rusticq-audio-jack')
        self.assertEqual(commands[1][-1],'/usr/share/polkit-1/actions/org.rusticq.audio-jack.policy')
    def test_install_cancel_aborts_without_hardware_apply(self):
        with patch.object(m.subprocess,'run',side_effect=m.subprocess.CalledProcessError(126,['pkexec'])) as run:
            with self.assertRaises(m.subprocess.CalledProcessError):m.install_helper()
        self.assertEqual(run.call_count,1)
        self.assertEqual(self.state,self.original)
    def test_repeat_apply_and_profile_switch_guard(self):
        m.transact('apply',self.profile);m.transact('apply',self.profile)
        with self.assertRaisesRegex(ValueError,'existing managed'):m.transact('apply',dict(self.profile,hint='yes'))

if __name__=='__main__':unittest.main()
