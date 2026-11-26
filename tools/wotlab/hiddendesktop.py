"""Start processes on a separate, invisible Windows desktop.

Windows created there never appear on the user's monitor and cannot steal focus. The
software renderer draws into memory, so engine logs and `shot` screenshots still work;
hardware renderers (D3D, Glide, DX11) generally need the visible desktop.
"""

from __future__ import annotations

import ctypes
import subprocess
import sys
from ctypes import wintypes

DESKTOP_NAME = "WoTModLab"
_GENERIC_ALL = 0x10000000
_INFINITE = 0xFFFFFFFF
_WAIT_TIMEOUT = 0x102


class _STARTUPINFOW(ctypes.Structure):
    _fields_ = [("cb", wintypes.DWORD), ("lpReserved", wintypes.LPWSTR), ("lpDesktop", wintypes.LPWSTR),
                ("lpTitle", wintypes.LPWSTR), ("dwX", wintypes.DWORD), ("dwY", wintypes.DWORD),
                ("dwXSize", wintypes.DWORD), ("dwYSize", wintypes.DWORD), ("dwXCountChars", wintypes.DWORD),
                ("dwYCountChars", wintypes.DWORD), ("dwFillAttribute", wintypes.DWORD),
                ("dwFlags", wintypes.DWORD), ("wShowWindow", wintypes.WORD), ("cbReserved2", wintypes.WORD),
                ("lpReserved2", ctypes.c_void_p), ("hStdInput", wintypes.HANDLE),
                ("hStdOutput", wintypes.HANDLE), ("hStdError", wintypes.HANDLE)]


class _PROCESS_INFORMATION(ctypes.Structure):
    _fields_ = [("hProcess", wintypes.HANDLE), ("hThread", wintypes.HANDLE),
                ("dwProcessId", wintypes.DWORD), ("dwThreadId", wintypes.DWORD)]


_desktop_handle = None


def available() -> bool:
    return sys.platform == "win32"


def _ensure_desktop() -> None:
    global _desktop_handle
    if _desktop_handle:
        return
    user32 = ctypes.WinDLL("user32", use_last_error=True)
    user32.CreateDesktopW.restype = wintypes.HANDLE
    h = user32.CreateDesktopW(DESKTOP_NAME, None, None, 0, _GENERIC_ALL, None)
    if not h:
        raise OSError(ctypes.get_last_error(), "CreateDesktopW failed")
    _desktop_handle = h  # kept open for the life of this Python process


class HiddenProcess:
    """Minimal Popen-like wrapper (pid, wait, returncode) for a process on the hidden desktop."""

    def __init__(self, cmd: list[str], cwd: str):
        _ensure_desktop()
        kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        self._k32 = kernel32
        si = _STARTUPINFOW()
        si.cb = ctypes.sizeof(si)
        si.lpDesktop = f"winsta0\\{DESKTOP_NAME}"
        pi = _PROCESS_INFORMATION()
        cmdline = ctypes.create_unicode_buffer(subprocess.list2cmdline(cmd))
        ok = kernel32.CreateProcessW(cmd[0], cmdline, None, None, False, 0, None, cwd,
                                     ctypes.byref(si), ctypes.byref(pi))
        if not ok:
            raise OSError(ctypes.get_last_error(), f"CreateProcessW failed for {cmd[0]}")
        kernel32.CloseHandle(pi.hThread)
        self._handle = pi.hProcess
        self.pid = pi.dwProcessId
        self.returncode: int | None = None
        self.args = cmd

    def poll(self) -> int | None:
        return self.wait(0) if self.returncode is None else self.returncode

    def wait(self, timeout: float | None = None) -> int | None:
        if self.returncode is not None:
            return self.returncode
        ms = _INFINITE if timeout is None else int(timeout * 1000)
        if self._k32.WaitForSingleObject(self._handle, ms) == _WAIT_TIMEOUT:
            if timeout == 0:
                return None
            raise subprocess.TimeoutExpired(self.args, timeout)
        code = wintypes.DWORD()
        self._k32.GetExitCodeProcess(self._handle, ctypes.byref(code))
        self.returncode = code.value
        self._k32.CloseHandle(self._handle)
        return self.returncode

    def communicate(self, timeout: float | None = None) -> tuple[bytes, bytes]:
        self.wait(timeout)
        return b"", b""
