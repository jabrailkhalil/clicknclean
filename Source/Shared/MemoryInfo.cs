using System;
using System.IO;
using System.Management;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace Clicknwin {
    internal sealed class ComputerDetails {
        [StructLayout(LayoutKind.Sequential)]struct MemoryInfo{
            public uint Length,Usage; public ulong Physical,Available,Page,FreePage,Virtual,FreeVirtual,Extended;
        }
        [DllImport("kernel32.dll")]static extern bool GlobalMemoryStatusEx(ref MemoryInfo info);
        internal static long AvailableBytes(){
            var mem=new MemoryInfo{Length=(uint)Marshal.SizeOf(typeof(MemoryInfo))};
            if(!GlobalMemoryStatusEx(ref mem))throw new IOException(L.T("Системный счётчик памяти недоступен."));
            return (long)mem.Available;
        }
    }
}
