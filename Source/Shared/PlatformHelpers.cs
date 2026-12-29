using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Media.Imaging;
using Microsoft.Win32;

namespace Clicknwin {
    // Per process, never persisted. A portable copy can move between Windows releases.
    internal sealed class WindowsProfile {
        internal readonly int Build,Revision;
        internal WindowsProfile(int build,int revision){Build=build;Revision=Math.Max(0,revision);}
        internal bool IsWindows10 {get{return Build>=10240&&Build<22000;}}
        internal bool IsWindows11 {get{return Build>=22000;}}
        internal bool XamlTaskbar {get{return Build>=22621;}}
        internal bool UseGlass(bool requested){return requested&&XamlTaskbar;}
        bool AtLeast(int build,int revision){return Build>build||Build==build&&Revision>=revision;}

        internal bool Supports(string id,int minimum=0){
            // Explorer's classic and XAML taskbars acquired these settings separately.
            switch(id){
                case "taskbar-small":return IsWindows10||AtLeast(26100,4484);
                case "endtask":case "hide-gallery":return AtLeast(22621,2361);
                case "taskbar-separate":return IsWindows10||AtLeast(22621,2361);
                case "seconds":return IsWindows10&&Build>=14393||AtLeast(22621,1778);
                default:return Build>=minimum;
            }
        }
        internal static WindowsProfile Detect(){
            // ProductName can still say Windows 10 after an upgrade to Windows 11.
            int build=Environment.OSVersion.Version.Build,revision=0,value;
            try{
                using(var info=Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion")){
                    if(info!=null){
                        if(Int32.TryParse(Convert.ToString(info.GetValue("CurrentBuildNumber")),out value)&&value>=10240)build=value;
                        Int32.TryParse(Convert.ToString(info.GetValue("UBR")),out revision);
                    }
                }
            }catch(System.Security.SecurityException){}catch(UnauthorizedAccessException){}catch(IOException){}
            return new WindowsProfile(build,revision);
        }
    }

    internal static partial class Platform {
        internal static string SystemExe(string name) { return Path.Combine(SystemDir,name); }
        internal static string Quote(string value) {
            if(value.IndexOf('"')>=0) throw new ArgumentException(L.T("Недопустимый символ в пути."));
            int trailing=value.Length-value.TrimEnd('\\').Length;
            return "\""+value+new string('\\',trailing)+"\"";
        }
        internal static void Open(string target,string args=null) {
            Process.Start(new ProcessStartInfo(target,args ?? "") {UseShellExecute=true});
        }
        internal static void EnsureNormal(string path) {
            for(string current=Path.GetFullPath(path); current!=null; current=Path.GetDirectoryName(current)){
                if((File.Exists(current)||Directory.Exists(current)) && (File.GetAttributes(current)&FileAttributes.ReparsePoint)!=0)
                    throw new IOException(L.T("Путь проходит через ссылку или точку подключения: ")+current);
            }
        }
        internal static void AtomicWrite(string path, byte[] bytes) {
            EnsureNormal(path);
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            string temp=path+"."+Guid.NewGuid().ToString("N")+".tmp";
            try {
                using(var f=new FileStream(temp,FileMode.CreateNew,FileAccess.Write,FileShare.None)){f.Write(bytes,0,bytes.Length);f.Flush(true);}
                if(File.Exists(path))File.Replace(temp,path,null);
                else File.Move(temp,path);
            }finally{if(File.Exists(temp))File.Delete(temp);}
        }
        internal static byte[] Resource(string name) {
            using(var src=Assembly.GetExecutingAssembly().GetManifestResourceStream(name)){
                if(src==null)throw new FileNotFoundException(L.T("Ресурс сборки не найден: ")+name);
                using(var dest=new MemoryStream()){src.CopyTo(dest);return dest.ToArray();}
            }
        }
        internal static string Known(string guid) {
            Guid id=new Guid(guid); IntPtr value;
            int hr=SHGetKnownFolderPath(ref id,0,IntPtr.Zero,out value);
            if(hr<0)return null;
            try{return Marshal.PtrToStringUni(value);}finally{Marshal.FreeCoTaskMem(value);}
        }
        internal static string Size(long bytes) {
            string[] units={L.T("Б"),L.T("КБ"),L.T("МБ"),L.T("ГБ"),L.T("ТБ")};
            double n=bytes; int i=0;
            while(n>=1024 && i<units.Length-1){n/=1024;i++;}
            return n.ToString(i==0?"0":"0.#")+" "+units[i];
        }
        internal static int Dword(string path,string name,int fallback) {
            object obj=Registry.GetValue(@"HKEY_CURRENT_USER\"+path,name,null);
            return obj==null?fallback:Convert.ToInt32(obj);
        }
        [DllImport("shell32.dll")]private static extern int SHGetKnownFolderPath(ref Guid r,uint flags,IntPtr token,out IntPtr path);
    }
}
