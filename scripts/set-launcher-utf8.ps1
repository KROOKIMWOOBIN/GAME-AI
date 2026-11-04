param([Parameter(Mandatory = $true)][string]$Path)
$ErrorActionPreference = 'Stop'
# JDK 21 converts JVM arguments with the process ANSI code page (JvmLauncher.cpp,
# copyStringArray/toACP). Request UTF-8 to support Korean paths on English Windows.
# Preserve the original DPI, UAC and compatibility manifest settings.
# https://learn.microsoft.com/windows/apps/design/globalizing/use-utf8-code-page
if (-not ('DaVinciUtf8Manifest' -as [type])) {
    Add-Type -ReferencedAssemblies 'System.dll','System.Xml.dll' -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
using System.Xml;
public static class DaVinciUtf8Manifest {
    private delegate bool LanguageCallback(IntPtr h, IntPtr type, IntPtr name, ushort lang, IntPtr data);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] private static extern IntPtr LoadLibraryEx(string path, IntPtr file, uint flags);
    [DllImport("kernel32.dll", SetLastError=true)] private static extern bool FreeLibrary(IntPtr h);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] private static extern bool EnumResourceLanguages(IntPtr h, IntPtr type, IntPtr name, LanguageCallback callback, IntPtr data);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] private static extern IntPtr FindResourceEx(IntPtr h, IntPtr type, IntPtr name, ushort lang);
    [DllImport("kernel32.dll", SetLastError=true)] private static extern uint SizeofResource(IntPtr h, IntPtr resource);
    [DllImport("kernel32.dll", SetLastError=true)] private static extern IntPtr LoadResource(IntPtr h, IntPtr resource);
    [DllImport("kernel32.dll", SetLastError=true)] private static extern IntPtr LockResource(IntPtr h);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] private static extern IntPtr BeginUpdateResource(string path, bool deleteExisting);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] private static extern bool UpdateResource(IntPtr h, IntPtr type, IntPtr name, ushort lang, byte[] bytes, uint size);
    [DllImport("kernel32.dll", SetLastError=true)] private static extern bool EndUpdateResource(IntPtr h, bool discard);
    public static void Apply(string path) {
        var type = (IntPtr)24;
        var name = (IntPtr)1;
        ushort language = 0;
        byte[] original;
        IntPtr module = LoadLibraryEx(path, IntPtr.Zero, 0x22);
        if (module == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error(), "LoadLibraryEx failed");
        try {
            LanguageCallback callback = (h, t, n, lang, data) => { language = lang; return false; };
            EnumResourceLanguages(module, type, name, callback, IntPtr.Zero);
            IntPtr resource = FindResourceEx(module, type, name, language);
            if (resource == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error(), "FindResourceEx failed");
            original = new byte[SizeofResource(module, resource)];
            Marshal.Copy(LockResource(LoadResource(module, resource)), original, 0, original.Length);
        } finally { FreeLibrary(module); }
        var doc = new XmlDocument();
        doc.XmlResolver = null;
        doc.LoadXml(Encoding.UTF8.GetString(original).TrimEnd('\0'));
        var settings = doc.SelectSingleNode("//*[local-name()='windowsSettings']");
        if (settings == null) throw new InvalidOperationException("Missing windowsSettings manifest element.");
        var codePage = settings.SelectSingleNode("*[local-name()='activeCodePage']");
        if (codePage == null) {
            codePage = doc.CreateElement("activeCodePage", "http://schemas.microsoft.com/SMI/2019/WindowsSettings");
            settings.AppendChild(codePage);
        }
        codePage.InnerText = "UTF-8";
        byte[] updated = new UTF8Encoding(false).GetBytes(doc.OuterXml);
        IntPtr update = BeginUpdateResource(path, false);
        if (update == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error(), "BeginUpdateResource failed");
        if (!UpdateResource(update, type, name, language, updated, (uint)updated.Length)) {
            int error = Marshal.GetLastWin32Error(); EndUpdateResource(update, true); throw new Win32Exception(error);
        }
        if (!EndUpdateResource(update, false)) throw new Win32Exception(Marshal.GetLastWin32Error(), "EndUpdateResource failed");
    }
}
'@
}
$launcherFile = Get-Item -LiteralPath ([IO.Path]::GetFullPath($Path))
$wasReadOnly = $launcherFile.IsReadOnly
try {
    $launcherFile.IsReadOnly = $false
    [DaVinciUtf8Manifest]::Apply($launcherFile.FullName)
} finally {
    (Get-Item -LiteralPath $launcherFile.FullName).IsReadOnly = $wasReadOnly
}
Write-Output 'Windows launcher manifest: UTF-8 process code page enabled'
