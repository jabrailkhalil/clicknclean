using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace Clicknwin {
    internal partial class Shell : Window {
        readonly StackPanel shelf=new StackPanel(),body=new StackPanel();
        readonly TextBlock heading=V.Text("",26,"Ink",true);
        readonly TextBlock status=V.Text("",13);
        readonly StackPanel tools=new StackPanel{Orientation=Orientation.Horizontal};
        readonly ScrollViewer scroll;
        readonly List<string> reports=new List<string>();
        Button report;
        bool busy;

        internal Shell(){
            Title=Brand.DisplayName;
            FontFamily=new FontFamily("Segoe UI Variable Text, Segoe UI");FontSize=14;
            UseLayoutRounding=true;SnapsToDevicePixels=true;
            WindowStartupLocation=WindowStartupLocation.CenterScreen;
            Width=Math.Min(795,SystemParameters.WorkArea.Width-24);
            Height=Math.Min(723,SystemParameters.WorkArea.Height-20);
            MinWidth=Math.Min(575,Width);MinHeight=Math.Min(406,Height);
            SetResourceReference(BackgroundProperty,"Canvas");SetResourceReference(ForegroundProperty,"Ink");
            var root=new Grid();
            var frame=new Border{Child=root,Padding=new Thickness(20,14,20,10)};
            frame.SetResourceReference(Border.BackgroundProperty,"Surface");V.Rows(root,0,0,-1,0);Content=frame;
            var header=V.Grid(-1,0);header.Margin=V.M(0,13);V.At(header,heading);V.At(header,tools,1);
            V.At(root,header);V.At(root,shelf,0,1);
            scroll=V.Scroll(body);body.Margin=new Thickness(0,0,8,0);
            V.At(root,scroll,0,2);
            status.Visibility=Visibility.Collapsed;status.Margin=V.M(7,2);
            status.TextWrapping=TextWrapping.NoWrap;status.TextTrimming=TextTrimming.CharacterEllipsis;
            V.Name(status,"status",L.T("Результат"));V.At(root,status,0,3);
            BuildTools();
            SourceInitialized+=(s,e)=>Skin.Chrome(this);
            Loaded+=(s,e)=>Render();
            PreviewKeyDown+=(s,e)=>{
                if(e.Key==Key.F5&&!busy){Reload();e.Handled=true;}
                if(e.Key==Key.Escape&&cleanup!=null){cleanup.Cancel();e.Handled=true;}
            };
            Closing+=(s,e)=>{
                if(!busy){CancelInspection();return;}
                e.Cancel=true;
                if(cleanup!=null){
                    cleanup.Cancel();
                    SetStatus(L.T("Завершаем текущую операцию…"));
                }
            };
        }
        void BuildTools(){
            Language=L.Tag;
            tools.Children.Clear();
            report=V.Btn(L.T("Отчёт"),ShowReport);report.Margin=new Thickness(0,0,8,0);
            report.IsEnabled=reports.Count!=0;
            report.ToolTip=L.S("Результаты за этот сеанс","Results from this session","本次运行的结果");
            V.Name(report,"report",L.T("Отчёт"));tools.Children.Add(report);
            Tool("language","\uE774",L.T("Язык"),SelectLanguage);
            Tool("theme",Skin.Dark?"\uE706":"\uE708",L.T("Сменить тему"),ToggleTheme);
            Tool("refresh","\uE72C",L.T("Обновить")+"  ·  F5",Reload);
        }
        void Tool(string id,string glyph,string caption,Action action){
            var button=V.IconButton(glyph,caption,action);
            V.Name(button,id,caption);button.Margin=new Thickness(2,0,0,0);
            tools.Children.Add(button);
        }
        void SelectLanguage(){
            if(busy)return;
            var sheet=new Sheet(this,L.T("Язык"),null);
            string[] codes={"system","en","ru","zh","de","fr","es"};
            string[] names={L.T("Как в Windows"),"English","Русский","简体中文","Deutsch","Français","Español"};
            string choice=L.Mode;
            for(int i=0;i<codes.Length;i++){
                string code=codes[i];
                var row=V.Grid(-1,24);row.Margin=new Thickness(10,9,10,9);
                V.At(row,V.Text(names[i],14,L.Mode==code?"Accent":"Ink",L.Mode==code));
                if(L.Mode==code)V.At(row,V.Icon("\uE73E",16,"Accent"),1);
                var button=V.Flat(row,()=>{choice=code;sheet.DialogResult=true;},names[i]);
                V.Name(button,"language-"+code,names[i]);
                if(i!=0)sheet.Body.Children.Add(V.Rule());
                sheet.Body.Children.Add(button);
            }
            sheet.ActionButton(L.T("Отмена"),false,false).IsCancel=true;
            if(sheet.ShowDialog()!=true||L.Mode==choice)return;
            try{L.Select(choice);BuildTools();Reload();}
            catch(Exception e){Error(L.T("Язык"),e);}
        }
        void ToggleTheme(){
            try{
                Skin.Cycle();Skin.Chrome(this);BuildTools();Render();
            }catch(Exception e){Error(L.T("Сменить тему"),e);}
        }
        void Heading(string text,string hint){heading.Text=text;}
        void Subhead(string text){var t=V.Text(text,16,"Ink",true);t.Margin=V.M(6,10);body.Children.Add(t);}
        void EnableControls(bool enabled){tools.IsEnabled=body.IsEnabled=shelf.IsEnabled=enabled;}
        void SetStatus(string text,string tone="Muted"){
            if(!String.IsNullOrEmpty(cleanResult)&&text==cleanResult){
                // DrawClean shows the full result above the list. Do not duplicate it in the footer.
                scroll.ScrollToTop();
                text=null;
            }
            status.Text=text??"";status.ToolTip=status.Text;
            status.SetResourceReference(TextBlock.ForegroundProperty,tone);
            status.Visibility=String.IsNullOrEmpty(text)?Visibility.Collapsed:Visibility.Visible;
        }
        void Record(string title,string state,string message){
            reports.Insert(0,DateTime.Now.ToString("t")+"  ·  "+title+"  ·  "+state+"\r\n"+message);
            if(reports.Count>40)reports.RemoveAt(reports.Count-1);
            report.IsEnabled=true;
        }
        void ShowReport(){
            Sheet.Report(this,L.T("Отчёт"),String.Join("\r\n\r\n",reports),true);
        }
        void Error(string title,Exception ex){
            string message=ex.GetBaseException().Message;
            Record(title,L.T("Ошибка"),message);SetStatus(message,"Alert");
            Sheet.Report(this,title,message);
        }
        void ScheduleRender(){
            if(IsLoaded&&!Dispatcher.HasShutdownStarted)
                Dispatcher.BeginInvoke(new Action(()=>{if(IsLoaded&&!busy)Render();}),DispatcherPriority.Background);
        }
        void Reload(){
            if(busy)return;
            ResetPage();SetStatus(null);scroll.ScrollToTop();Render();
        }
        void Render(){
            if(busy)return;
            shelf.Children.Clear();body.Children.Clear();DrawClean();
        }
        bool ReadyForSystemCleanup(){
            if(Platform.Admin)return true;
            if(!Sheet.Confirm(this,L.T("Нужны права администратора"),
                L.S("Click’n’Clean откроется с правами администратора и заново проверит файлы. Снова выберите нужные категории и подтвердите очистку.",
                "Click’n’Clean will reopen as administrator and scan again. Select the categories again and confirm cleanup.",
                "Click’n’Clean 将以管理员身份重新打开并再次扫描。请重新选择要清理的类别并确认。"),
                L.T("Перезапустить")))return false;
            try{
                using(var child=Process.Start(new ProcessStartInfo(Platform.Exe){UseShellExecute=true,Verb="runas",WorkingDirectory=Platform.SystemDir})){
                    if(child!=null)Close();
                }
            }catch(Win32Exception e){
                if(e.NativeErrorCode==1223)SetStatus(L.T("Запрос прав отменён."));
                else Error(Brand.DisplayName,e);
            }catch(Exception e){Error(Brand.DisplayName,e);}
            return false;
        }
        sealed class Outcome {
            internal readonly string Detail,Short;
            internal readonly bool Show;
            internal Outcome(string detail,string brief=null,bool show=false){Detail=detail;Short=brief;Show=show;}
        }
        async void RunAction(string name,Func<Task<Outcome>> work){
            if(busy)return;
            busy=true;EnableControls(false);SetStatus(L.T("Выполняется: ")+name+"…","Accent");
            try{
                var result=await work();
                if(result==null){SetStatus(null);return;}
                Record(name,L.T("Готово"),result.Detail);
                SetStatus(result.Short??result.Detail,"Good");
                if(result.Show)Sheet.Report(this,name,result.Detail);
            }catch(Exception e){Error(name,e);}
            finally{busy=false;EnableControls(true);Render();}
        }
    }
}
