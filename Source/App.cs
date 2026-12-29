using System;
using System.IO;
using System.Reflection;
using System.Security.Principal;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Markup;

[assembly: AssemblyTitle("Click’n’Clean")]
[assembly: AssemblyProduct("Click’n’Clean")]
[assembly: AssemblyCompany("jabrailkhalil")]
[assembly: AssemblyDescription("Review and clean Windows caches")]
[assembly: AssemblyVersion("0.1.0.0")]

namespace Clicknwin {
    internal static class Brand {
        internal const string DisplayName="Click’n’Clean";
    }
    internal static class App {
        // There is deliberately no command-line or scheduled deletion mode.
        [STAThread] static int Main(string[] args){
            if(args.Length!=0)return 2;
            try{
                var app=new Application();
                L.Initialize();
                Skin.Apply();
                using(var input=Assembly.GetExecutingAssembly().GetManifestResourceStream("theme.xaml"))
                    app.Resources.MergedDictionaries.Add((ResourceDictionary)XamlReader.Load(input));
                var shell=new Shell();
                return app.Run(shell);
            }catch(Exception e){
                MessageBox.Show(e.GetBaseException().Message,Brand.DisplayName,MessageBoxButton.OK,MessageBoxImage.Error);
                return 1;
            }
        }
    }

    internal static partial class Platform {
        internal static class Windows {
            internal static readonly bool IsWindows11=Environment.OSVersion.Version.Build>=22000;
        }
        internal static readonly string Win=Environment.GetFolderPath(Environment.SpecialFolder.Windows);
        internal static readonly string SystemDir=Environment.SystemDirectory;
        internal const string Personalize=@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize";
        internal static readonly string Exe=Assembly.GetExecutingAssembly().Location;
        internal static readonly string UserStore=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"ClicknClean");
        internal static bool Admin {
            get {
                using(var id=WindowsIdentity.GetCurrent())
                    return new WindowsPrincipal(id).IsInRole(WindowsBuiltInRole.Administrator);
            }
        }
    }

    // Only these two entries from the full program are needed by CacheSweep.
    internal static class Catalog {
        internal static readonly Entry[] All={
            new Entry("windows-cache","Загрузки Центра обновления"),
            new Entry("edge-cache","Загрузки обновлений Edge")
        };
        internal sealed class Entry {
            internal readonly string Id;
            readonly string source;
            internal string Title {get{return L.T(source);}}
            internal Entry(string id,string name){Id=id;source=name;}
        }
    }

    internal static class Worker {
        // Called in-process only, after the corresponding UI review. A Windows
        // elevation prompt opens a fresh scanner, never a pre-approved operation.
        internal static string Elevated(string id){
            if(!Platform.Admin)throw new UnauthorizedAccessException();
            if(Regex.IsMatch(id,@"\Awin-sweep-[0-9]{1,4}\z"))
                return WindowsCleanup.Run(id.Substring(10));
            if(Regex.IsMatch(id,@"\A(edge-cache|windows-cache)-[0-9A-F]{64}\z")){
                int split=id.LastIndexOf('-');
                return TempScan.CleanCache(id.Substring(0,split),id.Substring(split+1));
            }
            throw new ArgumentException("Unsupported cleanup category.");
        }
    }
}
