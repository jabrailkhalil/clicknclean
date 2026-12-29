using System;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace Clicknwin {
    internal sealed partial class SpaceScan {
        [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
        static extern SafeFileHandle CreateFileW(string path,int access,int share,IntPtr security,int disposition,int flags,IntPtr template);
        [DllImport("kernel32.dll",SetLastError=true)]
        static extern bool GetFileInformationByHandleEx(SafeFileHandle dir,int info,IntPtr output,int size);
        [DllImport("kernel32.dll",SetLastError=true)]
        static extern bool DeviceIoControl(SafeFileHandle device,uint code,byte[] query,int queryLength,
            [Out]byte[] reply,int replyLength,out int received,IntPtr overlapped);
        internal static int ReaderCount(DriveInfo drive){
            if(drive.DriveType!=DriveType.Fixed||Environment.ProcessorCount<4)return 1;
            // Request a seek-penalty descriptor only. No raw disk reads or elevation.
            const uint storageQueryProperty=0x2D1400;
            using(var volume=CreateFileW(@"\\.\"+drive.Name.Substring(0,2),0,7,IntPtr.Zero,3,0,IntPtr.Zero)){
                if(volume.IsInvalid)return 1;
                byte[] query=new byte[12],reply=new byte[12];int read;
                query[0]=7; // StorageDeviceSeekPenaltyProperty, PropertyStandardQuery
                if(!DeviceIoControl(volume,storageQueryProperty,query,query.Length,reply,reply.Length,out read,IntPtr.Zero)
                    ||read<9||reply[8]!=0)return 1;
                // Keep at least half the logical processors available to foreground work.
                return Math.Min(8,Environment.ProcessorCount/2);
            }
        }
    }
}
