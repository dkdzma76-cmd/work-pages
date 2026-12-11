"""대이작도 학습지 빌드: python3 build.py demo|prod  ->  public/<slug>[-demo]/index.html"""
import base64,os,sys
SLUG='daeijakdo-pzpanf'
mode=sys.argv[1] if len(sys.argv)>1 else 'demo'
d=os.path.dirname(os.path.abspath(__file__));repo=os.path.dirname(os.path.dirname(d))
R=lambda f:open(os.path.join(d,f),encoding='utf-8').read()
s=R('base.html')
def rep(a,b):
    global s
    assert a in s,a[:60]; s=s.replace(a,b,1)
b64=base64.b64encode(open(os.path.join(d,'map.webp'),'rb').read()).decode()
rep('src="map.webp"','src="data:image/webp;base64,'+b64+'"')
rep('<meta name="claude:viewport-fit-sides" content="cover">\n','')
rep('const save=()=>{try{localStorage.setItem(KEY,JSON.stringify(S))}catch(e){}};','let afterSave=()=>{},curKey=()=>KEY;\nconst save=()=>{try{localStorage.setItem(curKey(),JSON.stringify(S))}catch(e){};afterSave()};')
backend=R('backend-demo.js' if mode=='demo' else 'backend-supabase.js')
rep("\nprogress();\n}\n</script>","\nprogress();\n"+backend+"\n"+R('app.js')+"\n}\n</script>")
rep('<nav class="bar">',R('app.html')+'\n<nav class="bar">')
i=s.index('</style>')
s=s[:i]+'[hidden]{display:none!important}\nimg{max-width:100%}\n'+R('app.css')+s[i:]
i=s.index('</style>')+len('</style>')
head='<!doctype html>\n<html lang="ko">\n<head>\n<meta charset="utf-8">\n<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">\n<meta name="robots" content="noindex">\n'
if mode!='demo': head+='<script src="https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.min.js"></script>\n'
s=head+s[:i]+'\n</head>\n<body>'+s[i:]+'\n</body>\n</html>\n'
out=os.path.join(repo,'public',SLUG+('-demo' if mode=='demo' else ''))
os.makedirs(out,exist_ok=True);open(os.path.join(out,'index.html'),'w',encoding='utf-8').write(s);print(out,len(s))
