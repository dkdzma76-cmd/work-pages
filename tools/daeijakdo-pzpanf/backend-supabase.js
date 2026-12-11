/* ===== 정식 서버: Supabase jinro-compass (함수 이름 daeijakdo_pzpanf_*) ===== */
const SB_URL='https://vdsdjxzgwxrcwzafpvty.supabase.co';
const SB_KEY='eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZkc2RqeHpnd3hyY3d6YWZwdnR5Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTU1NDE4NTUsImV4cCI6MjExMTExNzg1NX0.1I6ltIVN0bFEo5SSiLwLvYBAffK3xpVG5omD68Klacg'; /* 공개(anon) 키 */
const ADMIN_MAIL='@insanjeong.example.com';
let sbToken=null;
async function rpc(fn,body){const r=await fetch(SB_URL+'/rest/v1/rpc/daeijakdo_pzpanf_'+fn,{method:'POST',headers:{'Content-Type':'application/json',apikey:SB_KEY,Authorization:'Bearer '+(sbToken||SB_KEY)},body:JSON.stringify(body)});
  if(r.status===401||r.status===403){sbToken=null;return {ok:false,msg:'로그인이 끝났어요. 다시 들어와 주세요.'}}
  if(!r.ok)throw new Error('server '+r.status);return r.json()}
const SB={
  studentLogin:a=>rpc('student_login',{p_cls:a.cls,p_name:a.name,p_pin:a.pin}),
  studentSetPin:a=>rpc('student_set_pin',{p_cls:a.cls,p_name:a.name,p_pin:a.pin}),
  studentSave:a=>rpc('student_save',{p_cls:a.cls,p_name:a.name,p_pin:a.pin,p_state:a.state,p_summary:a.summary}),
  teacherCheck:a=>rpc('teacher_check',{p_auth:a.auth}),
  staffList:a=>rpc('staff_list',{p_auth:a.auth}),
  staffGet:a=>rpc('staff_get',{p_auth:a.auth,p_cls:a.cls,p_name:a.name}),
  staffResetPin:a=>rpc('staff_reset_pin',{p_auth:a.auth,p_cls:a.cls,p_name:a.name}),
  adminDelete:a=>rpc('admin_delete',{p_auth:a.auth,p_cls:a.cls,p_name:a.name}),
  adminInfo:a=>rpc('admin_info',{p_auth:a.auth}),
  adminSave:a=>rpc('admin_save',{p_auth:a.auth,p_teacher_code:a.teacherCode,p_class_codes:a.classCodes}),
  async adminLogin({id,pw}){if(!id||!pw)return {ok:false,msg:'아이디와 비밀번호를 넣어 주세요.'};
    const r=await fetch(SB_URL+'/auth/v1/token?grant_type=password',{method:'POST',headers:{'Content-Type':'application/json',apikey:SB_KEY},body:JSON.stringify({email:(id.includes('@')?id:id+ADMIN_MAIL),password:pw})});
    if(!r.ok)return {ok:false,msg:'아이디나 비밀번호가 맞지 않아요.'};
    sbToken=(await r.json()).access_token;
    const chk=await rpc('admin_info',{p_auth:{role:'admin'}});
    if(!chk.ok){await SB.signOut();return {ok:false,msg:'관리자 계정이 아니에요.'}}return {ok:true}},
  async signOut(){if(sbToken){try{await fetch(SB_URL+'/auth/v1/logout',{method:'POST',headers:{apikey:SB_KEY,Authorization:'Bearer '+sbToken}})}catch(e){}}sbToken=null;return {ok:true}}
};
const api=(fn,args)=>SB[fn](args);
