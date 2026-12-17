// Uses only Node's built-in test runner and the local Firestore emulator.
// Run: firebase emulators:exec --only firestore --project demo-auto-scheduler
//      --config firebase.emulators.json "node --test test/security_test.mjs"
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';

const project = 'demo-auto-scheduler';
const host = process.env.FIRESTORE_EMULATOR_HOST;
if (!host) throw new Error('Run through emulators:exec. Production access is never allowed.');
const base = `http://${host}/v1/projects/${project}/databases/(default)/documents`;
function token(uid) {
  const encode = value => Buffer.from(JSON.stringify(value)).toString('base64url');
  return `${encode({ alg: 'none', typ: 'JWT' })}.${encode({
    sub: uid, user_id: uid, aud: project,
    iss: `https://securetoken.google.com/${project}`,
    iat: Math.floor(Date.now() / 1000), exp: Math.floor(Date.now() / 1000) + 3600,
    firebase: { sign_in_provider: 'custom', identities: {} },
  })}.`;
}
function value(v) {
  if (typeof v === 'string') return { stringValue: v };
  if (typeof v === 'boolean') return { booleanValue: v };
  if (typeof v === 'number') return { integerValue: String(v) };
  if (Array.isArray(v)) return { arrayValue: { values: v.map(value) } };
  return { mapValue: { fields: fields(v) } };
}
function fields(data) {
  return Object.fromEntries(Object.entries(data).map(([k, v]) => [k, value(v)]));
}
async function request(path, uid, method = 'GET', data) {
  return fetch(`${base}/${path}`, {
    method,
    headers: { Authorization: `Bearer ${uid === 'seed' ? 'owner' : token(uid)}`,
      'Content-Type': 'application/json' },
    body: data === undefined ? undefined : JSON.stringify({ fields: fields(data) }),
  });
}
const calendar = () => ({
  name: 'Team', ownerId: 'owner', members: ['owner', 'admin', 'editor', 'contributor', 'viewer', 'busy'],
  roles: { admin: 'admin', editor: 'editor', contributor: 'contributor', viewer: 'viewer', busy: 'freeBusy' },
  taskPermission: [], peoplePermission: [], pendingRequest: ['invited'],
});
const event = (createdBy = 'editor') => ({ title: 'Planning', createdBy, date: '2026-12-18', hour: '10:00' });
beforeEach(async () => {
  await fetch(`http://${host}/emulator/v1/projects/${project}/databases/(default)/documents`, { method: 'DELETE' });
  assert.equal((await request('schedulers/team', 'seed', 'PATCH', calendar())).status, 200);
  assert.equal((await request('schedulers/team/events/meeting', 'seed', 'PATCH', event())).status, 200);
});
test('outsiders cannot read calendars or events, even with a known ID', async () => {
  assert.equal((await request('schedulers/team', 'outsider')).status, 403);
  assert.equal((await request('schedulers/team/events/meeting', 'outsider')).status, 403);
});
test('viewer reads details but cannot create, edit or delete', async () => {
  assert.equal((await request('schedulers/team/events/meeting', 'viewer')).status, 200);
  assert.equal((await request('schedulers/team/events/new', 'viewer', 'PATCH', event('viewer'))).status, 403);
  assert.equal((await request('schedulers/team/events/meeting', 'viewer', 'PATCH', event())).status, 403);
  assert.equal((await request('schedulers/team/events/meeting', 'viewer', 'DELETE')).status, 403);
});
test('busy-only users cannot read private event documents', async () => {
  assert.equal((await request('schedulers/team', 'busy')).status, 200);
  assert.equal((await request('schedulers/team/events/meeting', 'busy')).status, 403);
});
test('contributors create and manage own events only', async () => {
  assert.equal((await request('schedulers/team/events/own', 'contributor', 'PATCH', event('contributor'))).status, 200);
  assert.equal((await request('schedulers/team/events/own', 'contributor', 'PATCH',
    { ...event('contributor'), title: 'Updated' })).status, 200);
  assert.equal((await request('schedulers/team/events/meeting', 'contributor', 'PATCH', event())).status, 403);
  assert.equal((await request('schedulers/team/events/meeting', 'contributor', 'DELETE')).status, 403);
  assert.equal((await request('schedulers/team/events/own', 'contributor', 'DELETE')).status, 200);
});
test('creator spoofing, owner role spoofing and self-escalation are denied', async () => {
  assert.equal((await request('schedulers/team/events/new', 'editor', 'PATCH', event('owner'))).status, 403);
  assert.equal((await request('schedulers/team/events/meeting', 'editor', 'PATCH', event('editor2'))).status, 403);
  const elevated = calendar(); elevated.roles.viewer = 'admin';
  assert.equal((await request('schedulers/team', 'viewer', 'PATCH', elevated)).status, 403);
  elevated.roles.viewer = 'owner';
  await request('schedulers/team', 'seed', 'PATCH', elevated);
  assert.equal((await request('schedulers/team/events/new', 'viewer', 'PATCH', event('viewer'))).status, 403);
});
test('permission overrides and membership revocation take effect on the next request', async () => {
  const changed = calendar();
  changed.permissionOverrides = { editor: { editAll: false, editOwn: false } };
  await request('schedulers/team', 'seed', 'PATCH', changed);
  assert.equal((await request('schedulers/team/events/meeting', 'editor', 'PATCH', event())).status, 403);
  changed.members = changed.members.filter(uid => uid !== 'editor');
  await request('schedulers/team', 'seed', 'PATCH', changed);
  assert.equal((await request('schedulers/team/events/meeting', 'editor')).status, 403);
});
test('only a pending invitee can accept membership without granting permissions', async () => {
  const changed = calendar();
  changed.members.push('invited'); changed.pendingRequest = []; changed.pendingInvitations = [];
  assert.equal((await request('schedulers/team', 'invited', 'PATCH', changed)).status, 200);
  changed.members.push('outsider');
  assert.equal((await request('schedulers/team', 'outsider', 'PATCH', changed)).status, 403);
});
test('legacy ownerID and taskPermission documents remain readable and editable', async () => {
  await request('schedulers/team', 'seed', 'PATCH', {
    name: 'Legacy', ownerID: 'owner', members: ['owner', 'editor'], taskPermission: ['editor'],
  });
  assert.equal((await request('schedulers/team/events/meeting', 'editor', 'PATCH', event())).status, 200);
  assert.equal((await request('schedulers/team/events/meeting', 'owner', 'DELETE')).status, 200);
});
test('admins can change another member role but cannot promote themselves or grant admin', async () => {
  const changed = calendar();
  changed.permissionTarget = 'viewer';
  changed.roles.viewer = 'contributor';
  changed.permissionOverrides = { viewer: {} };
  assert.equal((await request('schedulers/team', 'admin', 'PATCH', changed)).status, 200);
  changed.roles.viewer = 'admin';
  assert.equal((await request('schedulers/team', 'admin', 'PATCH', changed)).status, 403);
  changed.roles.viewer = 'contributor';
  changed.permissionTarget = 'admin';
  changed.roles.admin = 'owner';
  assert.equal((await request('schedulers/team', 'admin', 'PATCH', changed)).status, 403);
});
test('ownership transfer requires the current owner and an existing member', async () => {
  const changed = calendar(); changed.ownerId = 'viewer';
  assert.equal((await request('schedulers/team', 'editor', 'PATCH', changed)).status, 403);
  changed.ownerId = 'outsider'; changed.members.push('outsider');
  assert.equal((await request('schedulers/team', 'owner', 'PATCH', changed)).status, 403);
  changed.ownerId = 'viewer'; changed.members.pop();
  assert.equal((await request('schedulers/team', 'owner', 'PATCH', changed)).status, 200);
  assert.equal((await request('schedulers/team', 'owner', 'DELETE')).status, 403);
});
