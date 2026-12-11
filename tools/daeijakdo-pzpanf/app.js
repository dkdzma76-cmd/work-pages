/* ===== 학생·교사·관리자 화면 (api는 backend 파일이 정함) ===== */
const $=id=>document.getElementById(id);
const SECS=['warm','p1','p2','p3','p4','p5','end'];
let me=null,staff=null,viewing=false,rows=[],timer=null,busy=false,again=false,panelTab='list';
const stEl=document.createElement('span');
const meBox=document.createElement('span');meBox.className='me';
navEl.insertBefore(meBox,navEl.querySelector('.sp').nextSibling);
function applyState(st){S=JSON.parse(JSON.stringify(st||{}));
  all().forEach(el=>{const v=S[el.dataset.k];if(el.type==='radio')el.checked=!!v;else el.value=v==null?'':v;el.classList.remove('ok','no')});
  document.querySelectorAll('.okc,.noc').forEach(t=>t.classList.remove('okc','noc'));document.querySelectorAll('.q .res').forEach(r=>{r.textContent='';r.classList.remove('good')});
  document.querySelectorAll('.q.shown').forEach(q=>q.classList.remove('shown'));
  cp=(S.chart&&S.chart.length===5)?S.chart:[null,null,null,null,null];drawChart();progress();essay()}
function score(){let n=0,ok=0;document.querySelectorAll('#main [data-a]').forEach(el=>{if(!el.dataset.a)return;n++;if(el.dataset.a.split('|').some(a=>norm(a)===norm(el.value)))ok++});
  const rs=new Set();document.querySelectorAll('#main [data-r]').forEach(el=>rs.add(el.dataset.r));
  rs.forEach(r=>{n++;const rad=[...document.querySelectorAll(`[data-r="${r}"]`)];const pick=rad.find(x=>x.checked);if(pick&&pick.value===rad[0].dataset.ra)ok++});
  n++;if(chartOk())ok++;return ok+'/'+n}
function summary(){const p={};document.querySelectorAll('#nav [data-p]').forEach(b=>p[b.dataset.p]=parseInt(b.textContent)||0);return {progress:p,score:score(),essay:($('e3')||{}).value||''}}
function status(t,bad){stEl.textContent=t;stEl.className='st'+(bad?' bad':'')}
async function push(){if(!me||viewing)return;if(busy){again=true;return}busy=true;status('저장 중…');
  try{const r=await api('studentSave',{...me,state:S,summary:summary()});
    if(r&&r.ok)status('저장됨 '+new Date(r.savedAt).toLocaleTimeString('ko-KR',{hour:'2-digit',minute:'2-digit'}));else status((r&&r.msg)||'저장하지 못했어요',true)}
  catch(e){status('저장하지 못했어요. 인터넷을 확인해 주세요.',true)}
  busy=false;if(again){again=false;push()}}
afterSave=()=>{if(!me||viewing)return;status('저장 대기…');clearTimeout(timer);timer=setTimeout(push,1500)};
curKey=()=>me?KEY+'|'+me.cls+'|'+me.name:KEY;
function showMe(){meBox.innerHTML='';const who=document.createElement('b');who.textContent=me.cls+' · '+me.name;const out=document.createElement('button');out.className='btn';out.textContent='로그아웃';
  out.onclick=async()=>{clearTimeout(timer);if(busy||stEl.textContent.startsWith('저장 대기'))await push();me=null;try{sessionStorage.removeItem('dj-me')}catch(e){}location.reload()};
  meBox.append(who,stEl,out)}
function cleanName(s){return String(s||'').trim().replace(/\s+/g,' ')}
function enterAs(cred,r){me=cred;try{sessionStorage.setItem('dj-me',JSON.stringify(me))}catch(e){}
  applyState(r.state||{});if(!S['who-name']){$('who-name').value=S['who-name']=me.name}if(!S['who-team']){$('who-team').value=S['who-team']=me.cls}
  showMe();status(r.isNew?'비밀번호를 만들었어요. 답은 자동으로 저장돼요.':'불러왔어요');$('gate').hidden=true;if(r.isNew)push()}
let setting=false;
$('sForm').addEventListener('submit',async e=>{e.preventDefault();const err=$('sErr');err.textContent='';
  const cred={cls:$('sCls').value.trim(),name:cleanName($('sName').value),pin:$('sPin').value.trim()};
  if(!/^\d{4}$/.test(cred.pin)){err.textContent='비밀번호는 숫자 4자리예요.';return}
  if(setting&&$('sPin2').value.trim()!==cred.pin){err.textContent='두 비밀번호가 달라요. 다시 넣어 주세요.';return}
  $('sGo').disabled=true;
  try{const r=await api(setting?'studentSetPin':'studentLogin',cred);
    if(r.ok)enterAs(cred,r);
    else if(r.code==='set_pin'){setting=true;$('sPin2Wrap').hidden=false;$('sGo').textContent='비밀번호 만들고 들어가기';$('sHelp').textContent=r.msg;$('sPin2').focus()}
    else err.textContent=r.msg||'들어가지 못했어요.'}
  catch(e2){err.textContent='서버에 연결하지 못했어요. 인터넷을 확인해 주세요.'}
  $('sGo').disabled=false});
['sCls','sName'].forEach(id=>$(id).addEventListener('input',()=>{if(setting){setting=false;$('sPin2Wrap').hidden=true;$('sPin2').value='';$('sGo').textContent='들어가기'}}));
document.querySelectorAll('[data-gate]').forEach(b=>b.onclick=()=>{['sForm','tForm','aForm'].forEach(f=>$(f).hidden=f!==b.dataset.gate);const f=$(b.dataset.gate).querySelector('input');f&&f.focus()});
/* 교사·관리자 */
const pct=v=>`<span style="white-space:nowrap"><span class="meter"><i style="width:${Math.max(0,Math.min(100,v))}%"></i></span>${v}%</span>`;
const fmt=t=>t?new Date(t).toLocaleString('ko-KR',{month:'numeric',day:'numeric',hour:'2-digit',minute:'2-digit'}):'-';
function renderList(){const sel=$('pCls').value;const list=rows.filter(r=>!sel||r.cls===sel).sort((a,b)=>a.cls.localeCompare(b.cls)||a.name.localeCompare(b.name,'ko',{numeric:true}));
  $('pInfo').textContent=`학생 ${list.length}명 · 진행률은 빈칸을 채운 비율, 채점은 정답이 정해진 문제 중 맞은 개수예요.`;
  const L=['반','이름','전체','워밍업','①','②','③','④','⑤','마무리','채점','최근 저장','관리'];
  $('pBody').innerHTML=list.length?list.map(r=>{const i=rows.indexOf(r),p=r.progress||{};
    const tools=`<button class="btn" data-act="view" data-i="${i}">답 보기</button> <button class="btn" data-act="reset" data-i="${i}">${r.pinSet?'비밀번호 초기화':'초기화됨'}</button>`+(staff.role==='admin'?` <button class="btn warn" data-act="del" data-i="${i}">삭제</button>`:'');
    const c=[esc(r.cls),'<b>'+esc(r.name)+'</b>',pct(r.total||0),...SECS.map(k=>esc(p[k]||0)+'%'),esc(r.score||'-'),esc(fmt(r.updated)),tools];
    return '<tr>'+c.map((v,j)=>`<td class="${j>1&&j<12?'n':''}" data-l="${L[j]}">${v}</td>`).join('')+'</tr>'}).join(''):`<tr><td colspan="13">아직 들어온 학생이 없어요.</td></tr>`;
  $('pEssays').innerHTML=list.filter(r=>r.essay&&r.essay.trim()).map(r=>`<div class="card"><b>${esc(r.cls)} · ${esc(r.name)}</b><p style="white-space:pre-wrap;margin:6px 0 0">${esc(r.essay)}</p></div>`).join('')||'<p style="color:var(--mute)">아직 쓴 글이 없어요.</p>'}
async function loadList(){$('pInfo').textContent='불러오는 중…';const r=await api('staffList',{auth:staff});if(!r||!r.ok)throw new Error((r&&r.msg)||'불러오지 못했어요.');rows=r.rows||[];
  const cur=$('pCls').value;const cls=[...new Set(rows.map(x=>x.cls))].sort();$('pCls').innerHTML='<option value="">모든 반</option>'+cls.map(c=>`<option${c===cur?' selected':''}>${esc(c)}</option>`).join('');renderList()}
function tab(t){panelTab=t;$('pList').hidden=t!=='list';$('pSet').hidden=t!=='set';$('pVer').hidden=t!=='ver';
  $('pTabs').querySelectorAll('button').forEach(b=>b.setAttribute('aria-selected',b.dataset.t===t));
  if(t==='set'||t==='ver')loadAdmin()}
async function loadAdmin(){const r=await api('adminInfo',{auth:staff});if(!r.ok){$('pVer').textContent=r.msg;return}
  $('setCls').value=(r.classCodes||[]).join(', ');
  $('pVer').innerHTML=`<p>현재 버전 <b>${esc(r.version)}</b><span class="tag">관리자만 보여요</span></p>`+(r.changelog||[]).map(v=>`<h4>${esc(v.version)} · ${esc(v.date)}</h4><ul>${(v.items||[]).map(x=>`<li>${esc(x)}</li>`).join('')}</ul>`).join('')}
async function openPanel(auth){staff=auth;await loadList();$('gate').hidden=true;$('tpanel').hidden=false;
  $('pTitle').textContent=auth.role==='admin'?'관리자 화면':'교사 화면';
  $('pTabs').innerHTML=auth.role==='admin'?[['list','학생 관리'],['set','설정'],['ver','버전 기록']].map(([k,v])=>`<button type="button" role="tab" data-t="${k}">${v}</button>`).join(''):'';
  $('pTabs').querySelectorAll('button').forEach(b=>b.onclick=()=>tab(b.dataset.t));tab('list')}
$('tForm').addEventListener('submit',async e=>{e.preventDefault();$('tErr').textContent='';
  try{const auth={role:'teacher',code:$('tCode').value};const r=await api('teacherCheck',{auth});if(!r.ok)throw new Error(r.msg);await openPanel(auth)}catch(err){$('tErr').textContent=err.message||String(err)}});
$('aForm').addEventListener('submit',async e=>{e.preventDefault();$('aErr').textContent='';
  try{const r=await api('adminLogin',{id:$('aId').value.trim(),pw:$('aPw').value});if(!r.ok)throw new Error(r.msg);await openPanel({role:'admin'})}catch(err){$('aErr').textContent=err.message||String(err)}});
$('pCls').onchange=renderList;
$('pRefresh').onclick=()=>loadList().catch(err=>{$('pInfo').textContent=err.message});
$('pOut').onclick=async()=>{try{await api('signOut',{})}catch(e){}location.reload()};
$('pBody').addEventListener('click',async e=>{const b=e.target.closest('[data-act]');if(!b)return;const r=rows[+b.dataset.i];const act=b.dataset.act;
  if((act==='reset'||act==='del')&&!b.dataset.sure){b.dataset.sure='1';const t=b.textContent;b.textContent=act==='del'?'한 번 더 누르면 삭제':'한 번 더 누르면 초기화';setTimeout(()=>{if(b.isConnected){delete b.dataset.sure;b.textContent=t}},4000);return}
  b.disabled=true;
  try{if(act==='view'){const g=await api('staffGet',{auth:staff,cls:r.cls,name:r.name});if(!g.ok)throw new Error(g.msg);viewing=true;document.body.classList.add('viewing');applyState(g.state);
      all().forEach(el=>el.disabled=true);$('viewWho').textContent=`${r.cls} · ${r.name} 학생의 답을 보는 중이에요. 바꿀 수 없어요. 「확인하기」로 채점 결과를 볼 수 있어요.`;
      $('viewbar').hidden=false;$('tpanel').hidden=true;window.scrollTo(0,0)}
    else{const g=await api(act==='del'?'adminDelete':'staffResetPin',{auth:staff,cls:r.cls,name:r.name});if(!g.ok)throw new Error(g.msg);
      await loadList();$('pInfo').textContent=act==='del'?`${r.cls} · ${r.name} 학생을 지웠어요.`:`${r.cls} · ${r.name} 학생 비밀번호를 초기화했어요. 다음에 들어올 때 학생이 새로 만들어요.`}}
  catch(err){$('pInfo').textContent=err.message||String(err)}b.disabled=false});
$('viewBack').onclick=()=>{$('viewbar').hidden=true;$('tpanel').hidden=false;applyState({})};
$('setForm').addEventListener('submit',async e=>{e.preventDefault();const t=$('setTeacher').value.trim();$('setMsg').textContent='';
  if(t&&t.length<6){$('setMsg').textContent='교사 코드는 6자 이상이에요.';return}
  const codes=$('setCls').value.split(',').map(s=>s.trim()).filter(Boolean);
  const r=await api('adminSave',{auth:staff,teacherCode:t||null,classCodes:codes});$('setMsg').textContent=r.ok?'저장했어요.':(r.msg||'저장하지 못했어요');if(r.ok)$('setTeacher').value=''});
document.getElementById('reset').addEventListener('click',()=>{if(viewing)dlg.hidden=true});
(async()=>{let saved=null;try{saved=JSON.parse(sessionStorage.getItem('dj-me')||'null')}catch(e){}
  if(saved){try{const r=await api('studentLogin',saved);if(r.ok){enterAs(saved,r);return}}catch(e){}}
  $('sCls').focus()})();
