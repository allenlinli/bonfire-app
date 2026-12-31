// Pass the patched NodeBB src/activitypub/inbox.js from a trusted checkout.
const fs = require('node:fs');
const assert = require('node:assert/strict');
const source = fs.readFileSync(process.argv[2], 'utf8');
const start = source.indexOf('inbox.undo =');
const stop = source.indexOf('\n};', start);
assert(start >= 0 && stop > start);
const trial = require('./nodebb-votes.json');
const [like, undoRecord] = [trial[0],trial[1]];
assert.deepEqual(undoRecord.object,like);
const remote = like.object;
const actor = like.actor;
const events = [];
const votes = new Set();
const inbox = {};
let allowed = true;
const local = 'https://nodebb.example';
const helpers = {resolveLocalId: async uri => uri === local + '/post/7' ?
  {type: 'post', id: 7} : {}};
const context = {
  inbox, helpers, URL, nconf: {get: key => key === 'url_parsed' ? new URL(local) : local},
  posts: {exists: async id => [7, remote].includes(id),
    upvote: async (id, uid) => votes.add(id + uid),
    unvote: async (id, uid) => { events.push([id,uid]); votes.delete(id + uid); }},
  socketHelpers: {upvote() {}},
  privileges: {posts: {can: async () => allowed}},
  activitypub: {actors: {assert: async () => true}, helpers: {log() {}}, _constants: {},
    feps: {announce: async () => {}}},
  notifications: {rescind() {}},
};
require('node:vm').runInNewContext(source.slice(start, stop+3), context);
const likeStart = source.indexOf('inbox.like =');
const likeStop = source.indexOf('\n};', likeStart);
assert(likeStart >= 0 && likeStop > likeStart);
require('node:vm').runInNewContext(source.slice(likeStart,likeStop+3),context);
const undo = object => inbox.undo({body: {actor, object: {type: 'Like', actor, object}}});
(async () => {
  await undo(local + '/post/7');
  await inbox.like({body:{...like, object:{id:remote}}});
  assert.equal(votes.size,1);
  await inbox.undo({body:undoRecord});
  console.log('NodeBB remote post: 0 -> 1 ->',votes.size);
  assert.equal(votes.size,0);
  await undo({id: remote});
  await undo(remote + 'missing');
  await undo(local + '/unknown/7');
  await undo('https://[');
  assert.deepEqual(events, [[7, actor], [remote, actor], [remote, actor]]);
  allowed = false;
  await assert.rejects(undo(remote), /no-privileges/);
  assert.equal(events.length, 3);
  console.log('NodeBB Undo Like handler passed 7 cases (stubbed storage and permissions)');
})().catch(e => { console.error(e); process.exitCode = 1; });
