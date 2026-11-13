import importlib.util
from pathlib import Path
import unittest

spec=importlib.util.spec_from_file_location('migration', Path(__file__).parents[1]/'scripts/migrate.py')
migration=importlib.util.module_from_spec(spec)
spec.loader.exec_module(migration)

class MigrationTests(unittest.TestCase):
    def test_preserves_slot_settings_and_other_plugins(self):
        original={'bar':{'layout':{'left':[{'id':'other'}, {'id':'omarchy.menu','custom':True}, {'id':'omarchy.workspaces'}]}}, 'plugins':[{'id':'velunori.menu'},{'id':'other'}], 'disabledPlugins':['omarchy.menu'], 'cloneSourceRestores':['velunori.menu']}
        result=migration.migrate(original)
        self.assertEqual(result['bar']['layout']['left'],[{'id':'other'},{'id':'velunori.menu','custom':True},{'id':'omarchy.workspaces'}])
        self.assertEqual(result['plugins'],[{'id':'other'}])
        self.assertEqual(result['disabledPlugins'],original['disabledPlugins'])
        self.assertEqual(result['cloneSourceRestores'],original['cloneSourceRestores'])
        self.assertEqual(original['bar']['layout']['left'][1]['id'],'omarchy.menu')
        self.assertEqual(migration.migrate(result),result)
    def test_fresh_install_does_not_disable_builtin_before_enable(self):
        result=migration.migrate({'bar':{'layout':{'left':['omarchy.workspaces']}}})
        self.assertEqual(result['bar']['layout']['left'],[{'id':'velunori.menu'}, 'omarchy.workspaces'])
        self.assertNotIn('disabledPlugins',result)
    def test_deduplicates_menu_slots(self):
        result=migration.migrate({'bar':{'layout':{'left':['omarchy.menu','velunori.menu'],'right':['velunori.menu']}}})
        self.assertEqual(result['bar']['layout']['left'],[{'id':'velunori.menu'}])
        self.assertEqual(result['bar']['layout']['right'],[])

if __name__ == '__main__': unittest.main()
