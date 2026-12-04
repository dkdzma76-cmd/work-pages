// 인산정진로상담부 : 교사·학생 계정 일괄 생성 스크립트
// 사용법은 SETUP.md 의 4단계를 보세요.
//   SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... node provision.mjs
//   (선택) 같은 폴더의 roster.csv 에 "학번,이름" 줄을 적으면 이름이 함께 등록됩니다.
//   비밀번호 재발급: node provision.mjs --reset 30101
//
// SUPABASE_SERVICE_ROLE_KEY 에는 '비밀 키'(service_role 또는 sb_secret_…)를 넣습니다. 공개 키(anon/publishable)가 아닙니다.
// ⚠ 비밀 키는 이 컴퓨터에서만 쓰고, 웹페이지(index.html)에는 절대 넣지 마세요.
import { createClient } from '@supabase/supabase-js';
import fs from 'node:fs';
import crypto from 'node:crypto';

const url = process.env.SUPABASE_URL;
const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!url || !key) { console.error('SUPABASE_URL 과 SUPABASE_SERVICE_ROLE_KEY 환경변수를 먼저 설정해 주세요.'); process.exit(1); }

const MAIL = '@insanjeong.example.com';          // index.html 의 MAIL 값과 같아야 합니다
const sb = createClient(url, key, { auth: { autoRefreshToken: false, persistSession: false } });

const ALPHA = 'abcdefghjkmnpqrstuvwxyz23456789';  // 헷갈리는 글자(0,O,1,l,i) 제외
const pw = (n = 8) => Array.from({ length: n }, () => ALPHA[crypto.randomInt(ALPHA.length)]).join('');

async function findUserId(email) {
  for (let page = 1; page < 50; page++) {
    const { data, error } = await sb.auth.admin.listUsers({ page, perPage: 200 });
    if (error) throw error;
    const u = data.users.find(x => x.email === email);
    if (u) return u.id;
    if (data.users.length < 200) return null;
  }
  return null;
}

async function ensure(sid, name, cls, role, password) {
  const email = sid + MAIL;
  const { data, error } = await sb.auth.admin.createUser({ email, password, email_confirm: true });
  let id = data?.user?.id, created = true;
  if (error) {
    if (!/already|registered|exists/i.test(error.message)) throw new Error(`${sid}: ${error.message}`);
    id = await findUserId(email); created = false;
    if (!id) throw new Error(`${sid}: 이미 있는 계정을 찾지 못했어요`);
  }
  const { error: e2 } = await sb.from('profiles').upsert({ id, sid, name, cls, role });
  if (e2) throw new Error(`${sid}: ${e2.message}`);
  return { id, created };
}

// ── 비밀번호 재발급 ──
const ri = process.argv.indexOf('--reset');
if (ri > -1) {
  const sid = (process.argv[ri + 1] || '').toLowerCase();
  const id = await findUserId(sid + MAIL);
  if (!id) { console.error('그 학번의 계정이 없어요:', sid); process.exit(1); }
  const p = pw();
  const { error } = await sb.auth.admin.updateUserById(id, { password: p });
  if (error) throw error;
  console.log(`${sid} 새 비밀번호: ${p}`);
  process.exit(0);
}

// ── 명단 만들기 ──
const roster = new Map();
for (let c = 1; c <= 9; c++) for (let n = 1; n <= 18; n++) {
  const sid = '3' + String(c).padStart(2, '0') + String(n).padStart(2, '0');
  roster.set(sid, { name: sid, cls: c });
}
if (fs.existsSync('roster.csv')) {
  for (const line of fs.readFileSync('roster.csv', 'utf8').split(/\r?\n/)) {
    const [sid, name] = line.split(',').map(s => s && s.trim());
    if (!/^3(0[1-9])(0[1-9]|1[0-9]|2[0-9])$/.test(sid || '')) continue;
    roster.set(sid, { name: name || sid, cls: parseInt(sid.slice(1, 3), 10) });
  }
}

const out = ['학번,이름,초기비밀번호'];
const failed = [];

// ── 교사 ──
const tpw = process.env.TEACHER_PASSWORD || pw(10);
try {
  const r = await ensure('teacher', '교사', null, 'teacher', tpw);
  if (r.created) out.push(`teacher,교사,${tpw}`); else console.log('teacher 계정은 이미 있어요(비밀번호는 바뀌지 않음)');
} catch (e) { failed.push(e.message); }

// ── 학생 ──
for (const [sid, v] of roster) {
  const p = pw();
  try {
    const r = await ensure(sid, v.name, v.cls, 'student', p);
    if (r.created) out.push(`${sid},${v.name},${p}`);
  } catch (e) { failed.push(e.message); }
}

if (out.length > 1) {
  fs.writeFileSync('passwords.csv', '﻿' + out.join('\n') + '\n', { mode: 0o600 });
  console.log(`새로 만든 계정 ${out.length - 1}개 → passwords.csv (엑셀로 열 수 있어요). 학생에게 나눠 준 뒤 안전하게 지우세요.`);
} else console.log('새로 만든 계정이 없어요.');
if (failed.length) { console.error('\n실패:\n' + failed.join('\n')); process.exit(2); }
