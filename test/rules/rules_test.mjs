// Checks firestore.rules and storage.rules against the local emulators.
//
//   firebase emulators:start --only auth,firestore,storage --project demo-adaptive-planner
//   node test/rules/rules_test.mjs
//
// Only ever talks to 127.0.0.1, with the emulator's own unsigned tokens.
const project = 'demo-adaptive-planner';
const run = Date.now();
const encode = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const seconds = Math.floor(run / 1000);
const token = (uid) => `${encode({ alg: 'none', typ: 'JWT' })}.${encode({
  iss: `https://securetoken.google.com/${project}`, aud: project, sub: uid, user_id: uid,
  iat: seconds, exp: seconds + 3600, auth_time: seconds,
  firebase: { sign_in_provider: 'password', identities: {} },
})}.`;
const auth = (uid) => (uid ? { authorization: `Bearer ${token(uid)}` } : {});

const value = (v) =>
  v === null ? { nullValue: null }
  : typeof v === 'string' ? { stringValue: v }
  : typeof v === 'boolean' ? { booleanValue: v }
  : typeof v === 'number' ? { integerValue: String(v) }
  : v instanceof Date ? { timestampValue: v.toISOString() }
  : Array.isArray(v) ? { arrayValue: { values: v.map(value) } }
  : { mapValue: { fields: fields(v) } };
const fields = (o) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, value(v)]));

const documents = `http://127.0.0.1:8080/v1/projects/${project}/databases/(default)/documents`;
const firestore = async (method, path, uid, data) => (await fetch(`${documents}/${path}`, {
  method,
  headers: { ...auth(uid), 'content-type': 'application/json' },
  body: data && JSON.stringify({ fields: fields(data) }),
})).status;
const upload = async (name, type, size) => (await fetch(
  `http://127.0.0.1:9199/v0/b/${project}.appspot.com/o?name=${encodeURIComponent(name)}`,
  { method: 'POST', headers: { ...auth('alice'), 'content-type': type }, body: Buffer.alloc(size) },
)).status;

let failed = 0;
const check = (name, status, allowed) => {
  const ok = allowed ? status === 200 : status === 401 || status === 403;
  if (!ok) failed++;
  console.log(`${ok ? 'pass' : 'FAIL'}  ${status}  ${name}`);
};

const now = new Date();
const samples = {
  tasks: {
    userId: 'alice', title: 'Essay', description: null, deadline: now, priority: 'high',
    category: 'Study', requiredEnergy: 'low', isCompleted: false,
    subtasks: [{ id: '1', title: 'Plan', isCompleted: false, order: 0 }],
    completedAt: null, repeat: 'none', repeatDay: null, nextTaskId: null,
    createdAt: now, updatedAt: now,
  },
  journals: {
    userId: 'alice', text: 'A good day', date: now, mood: null, aiFeedback: null,
    actionableSteps: null, entryType: 'full',
  },
  moodCheckIns: { userId: 'alice', mood: 'calm', energyLevel: 'low', date: now, createdAt: now },
  focusSessions: { userId: 'alice', start: now, end: now, durationMinutes: 25, taskId: 'abc' },
};
const broken = {
  tasks: {
    'huge title': { title: 'x'.repeat(5000) }, 'title of the wrong type': { title: 7 },
    'unknown priority': { priority: 'mega' }, 'deadline as text': { deadline: 'soon' },
    'unknown field': { junk: 'x' }, 'endless subtasks': { subtasks: Array(500).fill('x') },
  },
  journals: {
    'huge text': { text: 'x'.repeat(200000) }, 'date as text': { date: 'today' },
    'unknown field': { junk: 'x' },
  },
  moodCheckIns: { 'huge mood': { mood: 'x'.repeat(5000) }, 'unknown field': { junk: 'x' } },
  focusSessions: {
    'negative minutes': { durationMinutes: -5 }, 'impossible minutes': { durationMinutes: 99999 },
    'unknown field': { junk: 'x' },
  },
};

for (const [name, sample] of Object.entries(samples)) {
  const path = `${name}/a${run}`;
  check(`${name}: create own`, await firestore('PATCH', path, 'alice', sample), true);
  check(`${name}: create for someone else`, await firestore('PATCH', `${name}/b${run}`, 'bob', sample), false);
  check(`${name}: create signed out`, await firestore('PATCH', `${name}/c${run}`, null, sample), false);
  check(`${name}: read own`, await firestore('GET', path, 'alice'), true);
  check(`${name}: read someone else's`, await firestore('GET', path, 'bob'), false);
  check(`${name}: list everyone's`, await firestore('GET', name, 'bob'), false);
  check(`${name}: update own`, await firestore('PATCH', path, 'alice', sample), true);
  check(`${name}: give away`, await firestore('PATCH', path, 'alice', { ...sample, userId: 'bob' }), false);
  check(`${name}: take over`, await firestore('PATCH', path, 'bob', { ...sample, userId: 'bob' }), false);
  for (const [what, change] of Object.entries(broken[name])) {
    check(`${name}: ${what}`, await firestore('PATCH', path, 'alice', { ...sample, ...change }), false);
  }
  check(`${name}: delete someone else's`, await firestore('DELETE', path, 'bob'), false);
  check(`${name}: delete own`, await firestore('DELETE', path, 'alice'), true);
}

const category = { name: 'Chess', nameLower: 'chess', createdAt: now };
const prefs = {
  userId: 'alice', dailyGoalMinutes: 240, workMinutes: 25, shortBreakMinutes: 5,
  longBreakMinutes: 15, longBreakInterval: 4, lastResetDate: '2026-1-1',
};
check('profile: own picture', await firestore('PATCH', 'users/alice', 'alice', { avatar: 'abc', updatedAt: now }), true);
check('profile: someone else', await firestore('GET', 'users/alice', 'bob'), false);
check('profile: unknown field', await firestore('PATCH', 'users/alice', 'alice', { admin: true }), false);
check('category: own', await firestore('PATCH', 'users/alice/categories/x', 'alice', category), true);
check('category: someone else', await firestore('PATCH', 'users/alice/categories/x', 'bob', category), false);
check('category: huge name', await firestore('PATCH', 'users/alice/categories/x', 'alice', { ...category, name: 'x'.repeat(5000) }), false);
check('focus settings: own', await firestore('PATCH', 'users/alice/focusPrefs/prefs', 'alice', prefs), true);
check('focus settings: only the reset date', await firestore('PATCH', 'users/alice/focusPrefs/new', 'alice', { lastResetDate: '2026-1-1' }), true);
check('focus settings: zero minute blocks', await firestore('PATCH', 'users/alice/focusPrefs/prefs', 'alice', { ...prefs, workMinutes: 0 }), false);
check('unknown place under a profile', await firestore('PATCH', 'users/alice/junk/x', 'alice', { a: 'b' }), false);
check('unknown collection', await firestore('PATCH', 'junk/x', 'alice', { userId: 'alice' }), false);

check('picture: own', await upload('avatars/alice.jpg', 'image/jpeg', 1000), true);
check('picture: someone else', await upload('avatars/bob.jpg', 'image/jpeg', 1000), false);
check('picture: web page', await upload('avatars/alice.jpg', 'text/html', 1000), false);
check('picture: SVG, which can hold scripts', await upload('avatars/alice.jpg', 'image/svg+xml', 1000), false);
check('picture: too large', await upload('avatars/alice.jpg', 'image/jpeg', 3 * 1024 * 1024), false);

console.log(failed ? `${failed} failed` : 'all passed');
process.exit(failed ? 1 : 0);
