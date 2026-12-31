import subprocess
import unittest
from unittest.mock import patch

from plan import plan, select


class SelectionTests(unittest.TestCase):
    def test_only_modified_design_notes(self):
        valid = b'M\0docs/design.md\0M\0docs/roadmap.md\0'
        self.assertEqual(select(valid), 'ci-docs')
        for other in [b'', valid[:-1], b'M\0', b'D\0docs/design.md\0', b'A\0docs/design.md\0',
                      b'R100\0old\0docs/design.md\0', b'C100\0old\0docs/design.md\0',
                      b'M\0docs/design.md\nunknown\0', b'M\0\xff\0', b'M\0docs/contract.md\0',
                      b'M\0.github/workflows/ci.yml\0', b'M\0Package.swift\0', b'M\0Makefile\0',
                      b'M\0contracts/v1/schema.json\0', b'M\0scripts/plan.py\0', b'M\0unknown\0']:
            self.assertEqual(select(other), 'ci', other)
            if other:
                self.assertEqual(select(valid+other), 'ci', other)

    @patch('plan.subprocess.check_output')
    def test_invalid_revision_dirty_or_failed_diff(self, git):
        for base in ['', 'main', '-x', '0'*39]:
            self.assertEqual(plan(base), 'ci')
        git.assert_not_called()
        for answers in [[b'dirty'], [OSError()], [b'', subprocess.CalledProcessError(1, 'git')]]:
            git.side_effect = answers
            self.assertEqual(plan('a'*40), 'ci')
        git.side_effect = [b'', b'M\0docs/design.md\0']
        self.assertEqual(plan('a'*40), 'ci-docs')


if __name__ == '__main__':
    unittest.main()
