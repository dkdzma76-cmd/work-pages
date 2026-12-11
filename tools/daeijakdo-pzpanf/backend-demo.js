/* ===== 데모 서버: 가짜 데이터, 이 브라우저 안에서만 돌아가요(실제 DB에 쓰지 않음) ===== */
const DEMO_KEY='dj-demo-db-v1';
const VERSION_INFO={version:'0.1.0 (데모)',changelog:[{version:'0.1.0',date:'2026-12-11',items:['첫 데모: 학생·교사·관리자 화면','학생 로그인(반 코드·이름·직접 만든 비밀번호 4자리)과 자동 저장','교사 화면: 진행률·채점·답 보기·비밀번호 초기화','관리자 화면: 교사 코드·반 코드 설정, 학생 삭제, 버전 기록']}]};
function demoSeed(){
  const names=[['6-1','1 가온'],['6-1','2 나래'],['6-1','3 다솜'],['6-2','1 라온'],['6-2','2 마루'],['6-2','3 바다']];
  const ratio=[.9,.6,.3,.75,.45,.1];const essays=['대이작도에는 풀등(썰물 때 드러나는 모래섬)이 있어요. 풀등이 줄어드는 까닭은 아직 주장이에요.','부아산 봉수대(불과 연기로 소식을 전하던 곳)에 올라가 보세요.','','등대(밤바다에 길을 알려 주는 높은 불빛)가 항구를 지켜요.','',''];
  let sd=11;const rnd=()=>(sd=sd*16807%2147483647)/2147483647;const db={settings:{teacher:'demo1234',classCodes:['6-1','6-2']},students:{}};
  names.forEach(([c,n],i)=>{const st={};all().forEach(el=>{const k=el.dataset.k;
      if(el.type==='radio'){if(rnd()<ratio[i]){if(el.value===el.dataset.ra)st[k]=true}else if(rnd()<ratio[i]&&el.value!==el.dataset.ra)st[k]=true;return}
      if(el.dataset.a&&rnd()<ratio[i])st[k]=el.dataset.a.split('|')[0];else if(el.dataset.ex&&rnd()<ratio[i])st[k]=el.dataset.ex;else if(el.tagName==='TEXTAREA'&&rnd()<ratio[i]*.6)st[k]='현장에서 관찰한 내용을 적었어요.'});
    st.e3=essays[i];if(ratio[i]>.5)st.chart=[1343,1356,1334,1313,1285];st['who-name']=n;st['who-team']=c;
    db.students[c+'|'+n]={cls:c,name:n,pin:'1111',state:st,updated:new Date(Date.now()-(i+1)*3600e3).toISOString()}});
  // 요약은 학습지에 답을 넣어 계산
  Object.values(db.students).forEach(s=>{applyState(s.state);s.summary=summary()});applyState({});return db}
let DB=null;
function demoDB(){if(DB)return DB;try{DB=JSON.parse(localStorage.getItem(DEMO_KEY)||'null')}catch(e){}if(!DB){DB=demoSeed();keepDB()}return DB}
function keepDB(){try{localStorage.setItem(DEMO_KEY,JSON.stringify(DB))}catch(e){}}
const bad=msg=>({ok:false,msg});
function staffOk(a){const d=demoDB();if(!a)return false;if(a.role==='admin')return demoAdmin;return a.role==='teacher'&&a.code===d.settings.teacher}
let demoAdmin=false;
const DEMO={
  studentLogin({cls,name,pin}){const d=demoDB();if(d.settings.classCodes.length&&!d.settings.classCodes.includes(cls))return bad('없는 반 코드예요. 선생님께 확인해 주세요.');
    const s=d.students[cls+'|'+name];if(!s||!s.pin)return {ok:false,code:'set_pin',msg:'처음 들어왔어요. 내가 쓸 비밀번호를 한 번 더 넣어 확인해 주세요.'};
    if(s.pin!==pin)return bad('비밀번호가 맞지 않아요. 잊었다면 선생님께 초기화를 부탁해요.');return {ok:true,state:s.state}},
  studentSetPin({cls,name,pin}){const d=demoDB();const k=cls+'|'+name;const s=d.students[k];if(s&&s.pin)return bad('이미 비밀번호가 있어요.');
    if(!/^\d{4}$/.test(pin))return bad('비밀번호는 숫자 4자리예요.');
    if(s){s.pin=pin;keepDB();return {ok:true,isNew:false,state:s.state}}d.students[k]={cls,name,pin,state:{},updated:null};keepDB();return {ok:true,isNew:true,state:{}}},
  studentSave({cls,name,pin,state,summary}){const s=demoDB().students[cls+'|'+name];if(!s||s.pin!==pin)return bad('다시 로그인해 주세요.');s.state=state;s.summary=summary;s.updated=new Date().toISOString();keepDB();return {ok:true,savedAt:s.updated}},
  teacherCheck({auth}){return staffOk(auth)?{ok:true}:bad('교사 코드가 맞지 않아요. (데모 코드: demo1234)')},
  adminLogin({id,pw}){if(!id||!pw)return bad('아이디와 비밀번호를 넣어 주세요.');demoAdmin=true;return {ok:true}},
  signOut(){demoAdmin=false;return {ok:true}},
  staffList({auth}){if(!staffOk(auth))return bad('권한이 없어요.');return {ok:true,rows:Object.values(demoDB().students).map(s=>{const p=(s.summary||{}).progress||{};
    const tot=Math.round(SECS.reduce((a,k)=>a+(+p[k]||0),0)/SECS.length);return {cls:s.cls,name:s.name,pinSet:!!s.pin,updated:s.updated,total:tot,progress:p,score:(s.summary||{}).score||'',essay:(s.summary||{}).essay||''}})}},
  staffGet({auth,cls,name}){if(!staffOk(auth))return bad('권한이 없어요.');const s=demoDB().students[cls+'|'+name];return s?{ok:true,state:s.state}:bad('학생을 찾지 못했어요.')},
  staffResetPin({auth,cls,name}){if(!staffOk(auth))return bad('권한이 없어요.');const s=demoDB().students[cls+'|'+name];if(!s)return bad('학생을 찾지 못했어요.');s.pin=null;keepDB();return {ok:true}},
  adminDelete({auth,cls,name}){if(!auth||auth.role!=='admin'||!demoAdmin)return bad('관리자만 지울 수 있어요.');delete demoDB().students[cls+'|'+name];keepDB();return {ok:true}},
  adminInfo({auth}){if(!auth||auth.role!=='admin'||!demoAdmin)return bad('관리자만 볼 수 있어요.');return {ok:true,classCodes:demoDB().settings.classCodes,...VERSION_INFO}},
  adminSave({auth,teacherCode,classCodes}){if(!auth||auth.role!=='admin'||!demoAdmin)return bad('관리자만 바꿀 수 있어요.');const d=demoDB();if(teacherCode)d.settings.teacher=teacherCode;d.settings.classCodes=classCodes||[];keepDB();return {ok:true}}
};
const api=(fn,args)=>new Promise(res=>setTimeout(()=>res(JSON.parse(JSON.stringify(DEMO[fn](JSON.parse(JSON.stringify(args)))))),120));
/* 데모 안내 띠 */
const demoBar=document.createElement('div');demoBar.className='demo';
demoBar.innerHTML='<b>데모 화면</b><span>가짜 데이터예요. 실제 서버에 저장되지 않아요.</span><span>학생: 반 코드 6-1 · 이름 1 가온 · 비밀번호 1111 (또는 새 이름으로 가입)</span><span>교사 코드: demo1234</span><span>관리자: 아무 아이디·비밀번호</span>';
const demoReset=document.createElement('button');demoReset.textContent='데모 처음으로';demoReset.onclick=()=>{try{localStorage.removeItem(DEMO_KEY);sessionStorage.clear();Object.keys(localStorage).filter(k=>k.startsWith(KEY)).forEach(k=>localStorage.removeItem(k))}catch(e){}location.reload()};
demoBar.append(demoReset);document.body.prepend(demoBar);
const setDemoH=()=>document.documentElement.style.setProperty('--demoH',demoBar.offsetHeight+'px');setDemoH();new ResizeObserver(setDemoH).observe(demoBar);
