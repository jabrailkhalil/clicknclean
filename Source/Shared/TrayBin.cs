using System;
using System.Runtime.InteropServices;
namespace Clicknwin {
    internal static class TrayBin {
        [StructLayout(LayoutKind.Sequential)]struct Info{public int Size;public long Bytes,Items;}
        [DllImport("shell32.dll",CharSet=CharSet.Unicode)]static extern int SHQueryRecycleBin(string path,ref Info data);
        [DllImport("shell32.dll",CharSet=CharSet.Unicode)]static extern int SHEmptyRecycleBin(IntPtr owner,string path,uint flags);
        internal static bool ReadSize(out long items,out long bytes){
            var info=new Info{Size=Marshal.SizeOf(typeof(Info))};
            int hr=SHQueryRecycleBin(null,ref info);
            items=info.Items;bytes=info.Bytes;
            return hr==0 && items>=0 && bytes>=0;
        }
        internal static bool EmptyReviewed(IntPtr owner,BinSnapshot reviewed,System.Threading.CancellationToken ct){
            if(reviewed==null||reviewed.Count==0||!reviewed.Matches(BinSnapshot.Read(ct)))return false;
            ct.ThrowIfCancellationRequested();
            // Windows retains its final confirmation. The Shell API empties all
            // current items, so a change during that dialog cannot be excluded.
            if(SHEmptyRecycleBin(owner,null,0)!=0)return false;
            var after=BinSnapshot.Read(System.Threading.CancellationToken.None);
            return after!=null&&after.Count==0;
        }
    }
}
