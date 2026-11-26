"""wotlab.coopprofile (M4.6.1): the co-op key profile - V switches the camera, declining a link moved to N, unbound
movement keys are restored, keys the player bound keep their binding (synthetic working copy)."""
import tempfile
import unittest
from pathlib import Path

from wotlab import coopprofile
from wotlab.workcopy import MARKER, WorkCopy

USER = "[Engine.Input]\nW=MoveForward\nA=\nS=MoveBackward\nD=StrafeRight\nSpace=\nV=circle decline\nLeftMouse=StrafeLeft\nK=PlayTaunt 4\n"


class CoopProfileTests(unittest.TestCase):
    def test_bindings_and_movement_repair(self):
        with tempfile.TemporaryDirectory() as t:
            root = Path(t)
            (root / MARKER).write_text("test\n", encoding="utf-8")
            (root / "System").mkdir()
            (root / "System" / "WoT.ini").write_text("[Engine.Engine]\nGameRenderDevice=SoftDrv.SoftwareRenderDevice\n", encoding="utf-8")
            (root / "System" / "User.ini").write_text(USER, encoding="utf-8")
            res = coopprofile.make(WorkCopy(root, protected=()), width=1280, height=720)
            user = (root / "System" / coopprofile.USER_INI).read_text(encoding="utf-8")
            self.assertIn("V=ToggleCamera", user)
            self.assertIn("N=circle decline", user)
            self.assertIn("LeftMouse=weave lance", user)
            self.assertIn("A=StrafeLeft", user)
            self.assertIn("Space=Jump", user)
            self.assertIn("K=PlayTaunt 4", user)
            self.assertEqual(res["repaired"], {"A": "StrafeLeft", "Space": "Jump"})


if __name__ == "__main__":
    unittest.main()
