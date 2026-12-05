using System;
using System.Globalization;
// Validate the grammar before JavaScriptSerializer (which accepts extensions).
internal sealed class StrictJson {
    string s; int p;
    internal static void Check(string text) {
        var x=new StrictJson {s=text};x.Value(0);x.Space();
        if(x.p!=text.Length) x.Fail();
    }
    void Fail() {throw new FormatException("JSON格式错误，位置："+p);}
    void Space(){while(p<s.Length && " \r\n\t".IndexOf(s[p])>=0)p++;}
    bool Take(char c){Space();if(p<s.Length && s[p]==c){p++;return true;}return false;}
    void String(){
        if(!Take('"'))Fail();
        while(p<s.Length){char c=s[p++];if(c=='"')return;if(c<32)Fail();
            if(c=='\\'){
                if(p==s.Length)Fail();c=s[p++];
                if(c=='u') {int n=Hex();if(n>=0xD800 && n<=0xDBFF){
                    if(p+2>s.Length || s[p++]!='\\' || s[p++]!='u')Fail();
                    int low=Hex();if(low<0xDC00 || low>0xDFFF)Fail();
                }else if(n>=0xDC00 && n<=0xDFFF)Fail();}
                else if("\"\\/bfnrt".IndexOf(c)<0)Fail();
            }
        }Fail();
    }
    int Hex(){if(p+4>s.Length)Fail();int n;if(!Int32.TryParse(s.Substring(p,4),NumberStyles.AllowHexSpecifier,CultureInfo.InvariantCulture,out n)) {Fail();return 0;}p+=4;return n;}
    bool Digit(){return p<s.Length && s[p]>='0' && s[p]<='9';}
    void Number(){
        int start=p;if(p<s.Length && s[p]=='-')p++;
        if(p<s.Length && s[p]=='0')p++;
        else {if(!Digit() || s[p]=='0')Fail();while(Digit())p++;}
        if(p<s.Length && s[p]=='.'){p++;if(!Digit())Fail();while(Digit())p++;}
        if(p<s.Length && (s[p]=='e'||s[p]=='E')){p++;if(p<s.Length && (s[p]=='+'||s[p]=='-'))p++;if(!Digit())Fail();while(Digit())p++;}
        double n;if(!Double.TryParse(s.Substring(start,p-start),NumberStyles.Float,CultureInfo.InvariantCulture,out n) || Double.IsInfinity(n)||Double.IsNaN(n))Fail();
    }
    void Value(int depth){
        if(depth>16)Fail();Space();if(p==s.Length)Fail();char c=s[p];
        if(c=='"'){String();return;}
        if(c=='{' || c=='['){p++;char end=c=='{'?'}':']';if(Take(end))return;
            do{if(c=='{'){String();if(!Take(':'))Fail();}Value(depth+1);if(Take(end))return;}while(Take(','));Fail();
        }
        foreach(string literal in new[]{"true","false","null"})if(s.Substring(p).StartsWith(literal,StringComparison.Ordinal)){p+=literal.Length;return;}
        Number();
    }
}
