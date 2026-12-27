using System.Threading;
using System;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;

namespace Clicknwin {
    internal partial class Shell {
        readonly HashSet<string> expanded=new HashSet<string>();
        void Fold(string id,string title,string hint,UIElement content){
            var area=V.Grid(0,-1,0);area.Margin=new Thickness(16,12,16,12);
            var label=V.Stack(V.Text(title,14,"Ink",true));
            if(!String.IsNullOrEmpty(hint)){var sub=V.Text(hint,12,"Muted");sub.Margin=V.M(3,0);label.Children.Add(sub);}
            label.Margin=new Thickness(0,0,12,0);V.At(area,label,1);
            var arrow=V.Icon("\uE70D",14);V.At(area,arrow,2);
            var part=V.Stack(V.Rule(),content);
            Action redraw=()=>{bool open=expanded.Contains(id);part.Visibility=open?Visibility.Visible:Visibility.Collapsed;arrow.Text=open?"\uE70E":"\uE70D";};
            var btn=V.Flat(area,()=>{if(!expanded.Add(id))expanded.Remove(id);redraw();},title);btn.ToolTip=L.T("Развернуть или свернуть · ")+title;
            V.Name(btn,"fold-"+id,title);redraw();
            var card=V.Box(V.Stack(btn,part));card.Margin=V.M(0,9);body.Children.Add(card);
        }
        static Button Preset(string id,string hint,Action apply){
            var b=V.Btn(L.T("Рекомендуемые"),apply);b.ToolTip=hint;
            b.Padding=new Thickness(10,5,10,5);b.Margin=new Thickness(0,0,6,0);
            V.Name(b,id+"-recommended",L.T("Рекомендуемые · ")+hint);return b;
        }
        static void FitTotal(Grid top,TextBlock text){
            text.TextWrapping=TextWrapping.NoWrap;text.TextTrimming=TextTrimming.CharacterEllipsis;
            top.SizeChanged+=(s,e)=>text.Visibility=e.NewSize.Width<605?Visibility.Collapsed:Visibility.Visible;
        }
        static Task<T> Sta<T>(Func<T> fn){
            var t=new TaskCompletionSource<T>();
            var thread=new Thread(()=>{try{t.SetResult(fn());}catch(Exception e){t.SetException(e);}}){IsBackground=true};
            thread.SetApartmentState(ApartmentState.STA);thread.Start();return t.Task;
        }
        static CheckBox Choice(string title,bool value){
            var c=new CheckBox{Content=V.Text(title,14),IsChecked=value,Margin=V.M(5,5),VerticalContentAlignment=VerticalAlignment.Center};
            c.SetResourceReference(Control.ForegroundProperty,"Ink");return c;
        }
    }
}
