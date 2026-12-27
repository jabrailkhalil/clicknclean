using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using Microsoft.Win32;

namespace Clicknwin {
    internal partial class TempFile {
        public string Path;public long Length;public DateTime Modified;
    }
    internal class TempScan {
        public readonly List<TempFile> Files=new List<TempFile>();
        internal readonly List<TempFile> Locked=new List<TempFile>();
        public int Skipped;
        internal long Recent;
        public long Bytes {get{return Files.Sum(f=>f.Length);}}
        internal static string Root {get{return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Temp");}}
        internal static TempScan Scan(string root){return Inspect(root,false);}
        internal static string CacheRoot(string id){
            if(id=="edge-cache")return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),@"Microsoft\EdgeUpdate\Download");
            if(id=="windows-cache")return Path.Combine(Platform.Win,@"SoftwareDistribution\Download");
            throw new ArgumentException(L.T("Неизвестный каталог кэша."));
        }
        internal static TempScan Inspect(string root,bool updateCache){
            return Collect(root,updateCache,CancellationToken.None);
        }
        internal static TempScan Collect(string root,bool updateCache,CancellationToken ct){
            var scan=new TempScan();var queue=new Stack<string>(); Platform.EnsureNormal(root);
            if(!Directory.Exists(root))return scan;
            var excluded=CacheExclusions.Current();
            queue.Push(root);DateTime limit=DateTime.UtcNow.AddDays(-7);
            while(queue.Count>0){
                ct.ThrowIfCancellationRequested();string dir=queue.Pop();
                try{
                    if(excluded.Contains(dir)||!TempFile.DirectoryMatches(dir)){scan.Skipped++;continue;}
                    foreach(var item in new DirectoryInfo(dir).EnumerateFileSystemInfos()){
                        ct.ThrowIfCancellationRequested();
                        if((item.Attributes&TempFile.Protected)!=0)continue;
                        if((item.Attributes&FileAttributes.Directory)!=0){queue.Push(item.FullName);continue;}
                        var info=(FileInfo)item;
                        if((info.Attributes&TempFile.Unsafe)!=0||
                            (!updateCache && !(info.Extension.Equals(".tmp",StringComparison.OrdinalIgnoreCase)||info.Extension.Equals(".temp",StringComparison.OrdinalIgnoreCase))))continue;
                        if(info.LastWriteTimeUtc>=limit||info.CreationTimeUtc>=limit){scan.Recent+=info.Length;continue;}
                        var file=new TempFile();
                        var state=file.Capture(info,false);
                        if(state==TempFile.Probe.Ready)scan.Files.Add(file);
                        else if(state==TempFile.Probe.Locked)scan.Locked.Add(file);
                        else if(state!=TempFile.Probe.Protected)scan.Skipped++;
                    }
                }catch(UnauthorizedAccessException){scan.Skipped++;}catch(IOException){scan.Skipped++;}
            }
            return scan;
        }
        internal string Digest(){
            var list=Files.OrderBy(f=>f.Path,StringComparer.Ordinal).Select(f=>f.Path+"\0"+f.Length+"\0"+f.Modified.Ticks+"\0"+f.Identity);
            using(var sha=System.Security.Cryptography.SHA256.Create())
                return BitConverter.ToString(sha.ComputeHash(Encoding.Unicode.GetBytes(String.Join("\r\n",list)))).Replace("-","");
        }
        internal static string CleanCache(string target,string digest){
            string root=CacheRoot(target);
            string[] busy=target=="edge-cache"?new[]{"MicrosoftEdgeUpdate","MicrosoftEdgeUpdateCore"}:new[]{"MoUsoCoreWorker","TiWorker","SetupHost","wuauclt"};
            if(busy.Any(n=>Process.GetProcessesByName(n).Length>0))throw new IOException(L.T("Сейчас работает средство обновления. Повторите после завершения."));
            var scan=Inspect(root,true);
            if(scan.Digest()!=digest)throw new IOException(L.T("Список файлов изменился. Повторите сканирование."));
            return scan.Clean(root);
        }
        internal string Clean(string root){
            string prefix=Path.GetFullPath(root).TrimEnd('\\')+"\\";
            var excluded=CacheExclusions.Current();var changes=Stopwatch.StartNew();
            int removed=0,skip=Skipped+Locked.Count;long bytes=0;
            foreach(var entry in Files){
                try{
                    string path=Path.GetFullPath(entry.Path);
                    if(!path.StartsWith(prefix,StringComparison.OrdinalIgnoreCase))throw new IOException(L.T("Путь вне временной папки."));
                    if(changes.ElapsedMilliseconds>180){excluded=CacheExclusions.Current();changes.Restart();}
                    if(excluded.Contains(path)){skip++;continue;}
                    Platform.EnsureNormal(path);
                    if(entry.Remove()!=TempFile.Probe.Ready){skip++;continue;}
                    removed++;bytes+=entry.Length;
                }catch(UnauthorizedAccessException){skip++;}catch(IOException){skip++;}
            }
            return L.T("Удалено файлов: ")+removed+" ("+Platform.Size(bytes)+L.T("). Пропущено: ")+skip+".";
        }
    }
    internal static class LockOwners {
        [StructLayout(LayoutKind.Sequential)]internal struct Unique {public uint Id;public System.Runtime.InteropServices.ComTypes.FILETIME Start;}
        [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)]internal struct Info {
            public Unique Proc;
            [MarshalAs(UnmanagedType.ByValTStr,SizeConst=256)]public string Name;
            [MarshalAs(UnmanagedType.ByValTStr,SizeConst=64)]public string Service;
            public uint Type,Status,Session;
            [MarshalAs(UnmanagedType.Bool)]public bool Restartable;
        }
        [DllImport("rstrtmgr.dll",CharSet=CharSet.Unicode)]internal static extern int RmStartSession(out uint handle,int flags,StringBuilder key);
        [DllImport("rstrtmgr.dll",CharSet=CharSet.Unicode)]static extern int RmRegisterResources(uint handle,uint count,string[] names,uint n2,IntPtr apps,uint n3,IntPtr services);
        [DllImport("rstrtmgr.dll")]internal static extern int RmGetList(uint handle,out uint needed,ref uint count,[In,Out] Info[] list,out uint reasons);
        [DllImport("rstrtmgr.dll")]internal static extern int RmEndSession(uint handle);
        internal static string Find(string path){
            var all=Owners(path);
            return all.Length==0?L.T("Restart Manager не обнаружил приложений, удерживающих этот файл."):
                String.Join("\r\n",all.Select(v=>v.Name+"  ·  PID "+v.Proc.Id));
        }
        static Info[] Owners(string path){
            uint session;int e=RmStartSession(out session,0,new StringBuilder(33));if(e!=0)throw new Win32Exception(e);
            try{
                e=RmRegisterResources(session,1,new[]{path},0,IntPtr.Zero,0,IntPtr.Zero);if(e!=0)throw new Win32Exception(e);
                uint needed,count=0,flags;Info[] items=null;
                for(int attempt=0;attempt<5;attempt++){
                    e=RmGetList(session,out needed,ref count,items,out flags);
                    if(e==0)break;if(e!=234)throw new Win32Exception(e);
                    count=needed;items=new Info[count];
                }
                if(e!=0)throw new Win32Exception(e);
                return count==0?new Info[0]:items.Take((int)count).ToArray();
            }finally{RmEndSession(session);}
        }
    }
}
