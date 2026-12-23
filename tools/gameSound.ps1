# SimpleTune: keeps the test game from being heard.
# Responsibility: mute the game in Windows' volume mixer and take that mute off again. The game itself
# plays at the player's own volume, so its sound is in use, and a minimized game is not silent by itself.
# Loaded by game.ps1 (keep the two files in the same folder). Developer tool, never packed.

if (-not ("SimpleTuneDev.Mixer" -as [type])) {
  # Windows' Core Audio interfaces. Methods that are not used stand there only to keep the order.
  Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
namespace SimpleTuneDev {
  [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class DeviceEnumerator {}
  [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IDeviceEnumerator { [PreserveSig] int EnumAudioEndpoints(int flow, int stateMask, out IDeviceCollection devices); }
  [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IDeviceCollection { [PreserveSig] int GetCount(out int count); [PreserveSig] int Item(int index, out IDevice device); }
  [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IDevice { [PreserveSig] int Activate(ref Guid id, int context, IntPtr parameters, [MarshalAs(UnmanagedType.IUnknown)] out object result); }
  [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface ISessionManager { void Unused1(); void Unused2(); [PreserveSig] int GetSessionEnumerator(out ISessionEnumerator sessions); }
  [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface ISessionEnumerator { [PreserveSig] int GetCount(out int count); [PreserveSig] int GetSession(int index, [MarshalAs(UnmanagedType.IUnknown)] out object session); }
  [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface ISessionControl {
    void Unused1(); void Unused2(); void Unused3(); void Unused4(); void Unused5(); void Unused6();
    void Unused7(); void Unused8(); void Unused9(); void Unused10(); void Unused11();
    [PreserveSig] int GetProcessId(out uint id);
  }
  [ComImport, Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface ISimpleVolume {
    void Unused1(); void Unused2();
    [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool isMuted, ref Guid context);
    [PreserveSig] int GetMute([MarshalAs(UnmanagedType.Bool)] out bool isMuted);
  }
  public static class Mixer {
    // Mutes or unmutes a program on every output device. found: how many sounds it has open there.
    // Returns how many of them were changed.
    public static int SetMute(uint processId, bool isMuted, out int found) {
      int changed = 0, deviceCount;
      found = 0;
      IDeviceCollection devices;
      Marshal.ThrowExceptionForHR(((IDeviceEnumerator)new DeviceEnumerator()).EnumAudioEndpoints(0, 1, out devices));
      devices.GetCount(out deviceCount);
      for (int d = 0; d < deviceCount; d++) {
        IDevice device; object manager; ISessionEnumerator sessions; int sessionCount;
        Guid managerId = typeof(ISessionManager).GUID, context = Guid.Empty;
        if (devices.Item(d, out device) != 0 || device.Activate(ref managerId, 23, IntPtr.Zero, out manager) != 0) continue;
        if (((ISessionManager)manager).GetSessionEnumerator(out sessions) != 0) continue;
        sessions.GetCount(out sessionCount);
        for (int s = 0; s < sessionCount; s++) {
          object session; uint owner; bool wasMuted;
          if (sessions.GetSession(s, out session) != 0) continue;
          ((ISessionControl)session).GetProcessId(out owner);
          if (owner != processId) continue;
          found++;
          ((ISimpleVolume)session).GetMute(out wasMuted);
          if (wasMuted == isMuted) continue;
          Marshal.ThrowExceptionForHR(((ISimpleVolume)session).SetMute(isMuted, ref context));
          changed++;
        }
      }
      return changed;
    }
  }
}
"@
}

# Windows remembers the mute after the game has closed, also after a crash. This file stands for a mute
# that a test has made and that has not been taken off yet. A mute of the player's own makes no file.
$muteMark = Join-Path $userFolder "st_dev\gameIsMuted"

function Get-GameProcessId {
  $game = Get-Process "BeamNG.drive.x64" -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if ($game) { return $game.Id }
  return 0
}

# Mutes the game first and gives it the player's own volume only when that has worked.
function Start-SilentSound {
  $found = 0
  $changed = [SimpleTuneDev.Mixer]::SetMute((Get-GameProcessId), $true, [ref]$found)
  if ($changed) { New-Item -ItemType File -Path $muteMark -Force | Out-Null }
  if (-not $found) { Write-Host "Windows shows no sound of the game, so its volume stays at 0."; return }
  Invoke-Lua "settings.setState({AudioMasterVol = jsonReadFile('st_dev/playerDisplay/settings.json').AudioMasterVol or settings.impl.defaultValues.AudioMasterVol})" | Out-Null
}

# Before the game closes: volume to 0, then the mute off, so that nothing is heard and nothing stays muted.
function Stop-SilentSound {
  if (-not (Test-Path $muteMark)) { return }
  $found = 0
  $id = Get-GameProcessId
  if ($id -and (Test-Server)) {
    Invoke-Lua "settings.setState({AudioMasterVol = 0})" | Out-Null
    Start-Sleep -Milliseconds 300
  }
  if ($id) { [SimpleTuneDev.Mixer]::SetMute($id, $false, [ref]$found) | Out-Null }
  if ($found) { Remove-Item $muteMark }
  else { Write-Host "The game was gone before its mute in Windows' volume mixer was taken off. Run start and stop once, or unmute it there." }
}
