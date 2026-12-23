// Firestore security rules tests. Run on the emulator:
//   cd firebase && npm install && npm test
// See docs/architecture.md §6 for the permission table these check.
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  limit,
  deleteDoc,
  writeBatch,
} from 'firebase/firestore';

const COURSE = 'database_systems';
const CODE = 'ABC234';

let env;

// Contexts. Instructors sign in with a password; students anonymously.
const instructor = () =>
  env.authenticatedContext('teacher', { firebase: { sign_in_provider: 'password' } }).firestore();
const otherInstructor = () =>
  env.authenticatedContext('teacher2', { firebase: { sign_in_provider: 'password' } }).firestore();
const student = (uid = 'student1') =>
  env.authenticatedContext(uid, { firebase: { sign_in_provider: 'anonymous' } }).firestore();
const nobody = () => env.unauthenticatedContext().firestore();
// A student who linked their anonymous account to Google (same UID).
const linked = (uid = 'student1') =>
  env.authenticatedContext(uid, { firebase: { sign_in_provider: 'google.com' } }).firestore();
// Signed in with a password but not in the instructors list.
const unapproved = () =>
  env.authenticatedContext('stranger', { firebase: { sign_in_provider: 'password' } }).firestore();

const question = (id, status) => ({
  id,
  version: 1,
  concept_ids: ['primary_key'],
  prompt: { ar: 'سؤال', en: 'Question' },
  options: [
    { id: 'a', text: { ar: 'أ', en: 'A' } },
    { id: 'b', text: { ar: 'ب', en: 'B' } },
  ],
  provenance: { source: 'team', status },
});

const response = (uid, overrides = {}) => ({
  participant_id: uid,
  question_id: 'q_ok',
  question_version: 1,
  selected_option_id: 'a',
  display_language: 'ar',
  free_text: null,
  submitted_at: serverTimestamp(),
  ...overrides,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-bousla',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});

after(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'instructors', 'teacher'), { email: 'teacher@example.com' });
    await setDoc(doc(db, 'instructors', 'teacher2'), { email: 'teacher2@example.com' });
    await setDoc(doc(db, 'courses', COURSE), {
      name: { ar: 'أنظمة قواعد البيانات', en: 'Database Systems' },
      owner_id: 'teacher',
    });
    await setDoc(doc(db, 'courses', COURSE, 'questions', 'q_ok_v1'), question('q_ok', 'approved'));
    await setDoc(doc(db, 'courses', COURSE, 'questions', 'q_draft_v1'), question('q_draft', 'pending_review'));
    await setDoc(doc(db, 'courses', COURSE, 'answer_keys', 'q_ok_v1'), {
      question_id: 'q_ok', question_version: 1, correct_option_id: 'a',
    });
    await setDoc(doc(db, 'sessions', CODE), {
      code: CODE,
      course_id: COURSE,
      owner_id: 'teacher',
      questions: [{ question_id: 'q_ok', version: 1 }],
      question_keys: ['q_ok_v1'],
      status: 'open',
      feedback_released: false,
    });
  });
});

const closeSession = () =>
  env.withSecurityRulesDisabled((ctx) =>
    updateDoc(doc(ctx.firestore(), 'sessions', CODE), { status: 'closed' }));

describe('approved instructors', () => {
  test('an account not in the list is not an instructor', async () => {
    const db = unapproved();
    await assertFails(setDoc(doc(db, 'courses', 'mine'), { owner_id: 'stranger' }));
    await assertFails(getDocs(query(collection(db, 'courses'), where('owner_id', '==', 'stranger'))));
    await assertFails(getDoc(doc(db, 'courses', COURSE, 'answer_keys', 'q_ok_v1')));
    await assertFails(getDocs(query(collection(db, 'sessions'), where('owner_id', '==', 'stranger'))));
  });

  test('a removed instructor loses access to their own course', async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      deleteDoc(doc(ctx.firestore(), 'instructors', 'teacher')));
    await assertFails(getDoc(doc(instructor(), 'courses', COURSE, 'answer_keys', 'q_ok_v1')));
    await assertFails(updateDoc(doc(instructor(), 'sessions', CODE), { status: 'closed' }));
  });

  test('users check only their own entry', async () => {
    await assertSucceeds(getDoc(doc(instructor(), 'instructors', 'teacher')));
    await assertSucceeds(getDoc(doc(unapproved(), 'instructors', 'stranger')));
    await assertFails(getDoc(doc(unapproved(), 'instructors', 'teacher')));
    await assertFails(getDocs(collection(instructor(), 'instructors')));
    await assertFails(getDoc(doc(nobody(), 'instructors', 'teacher')));
  });

  test('nobody approves themselves from the app', async () => {
    await assertFails(setDoc(doc(unapproved(), 'instructors', 'stranger'), { email: 'x' }));
    await assertFails(setDoc(doc(student(), 'instructors', 'student1'), { email: 'x' }));
    await assertFails(updateDoc(doc(instructor(), 'instructors', 'teacher'), { role: 'admin' }));
    await assertFails(setDoc(doc(instructor(), 'instructors', 'teacher3'), { email: 'x' }));
    await assertFails(deleteDoc(doc(instructor(), 'instructors', 'teacher2')));
  });

  test('a large batch by the owner stays within the rules lookup limit', async () => {
    const db = instructor();
    const batch = writeBatch(db);
    for (let i = 0; i < 40; i++) {
      batch.set(doc(db, 'courses', COURSE, 'questions', `bulk${i}_v1`), question(`bulk${i}`, 'pending_review'));
      batch.set(doc(db, 'courses', COURSE, 'answer_keys', `bulk${i}_v1`), {
        question_id: `bulk${i}`, question_version: 1, correct_option_id: 'a',
      });
    }
    await assertSucceeds(batch.commit());
  });
});

describe('past sessions', () => {
  test('the owner creates a titled session and lists their sessions of a course', async () => {
    await assertSucceeds(setDoc(doc(instructor(), 'sessions', 'NEW234'), {
      code: 'NEW234', course_id: COURSE, owner_id: 'teacher',
      questions: [{ question_id: 'q_ok', version: 1 }], question_keys: ['q_ok_v1'],
      status: 'open', feedback_released: false,
      title: { ar: 'المفتاح الأساسي', en: 'Primary Key' },
      created_at: serverTimestamp(),
    }));
    const list = (db, owner) => getDocs(query(collection(db, 'sessions'),
      where('owner_id', '==', owner), where('course_id', '==', COURSE)));
    const mine = await assertSucceeds(list(instructor(), 'teacher'));
    if (mine.size !== 2) throw new Error('expected 2 sessions, got ' + mine.size);
    await assertFails(list(otherInstructor(), 'teacher'));
    await assertFails(list(student(), 'teacher'));
  });

  test('the owner renames a session; only a short {ar, en} title', async () => {
    const ref = (db) => doc(db, 'sessions', CODE);
    await assertSucceeds(updateDoc(ref(instructor()), {
      title: { ar: 'مراجعة المفاتيح', en: 'Keys review' },
    }));
    await assertFails(updateDoc(ref(instructor()), { title: { ar: 'x'.repeat(121), en: 'x' } }));
    await assertFails(updateDoc(ref(instructor()), { title: { ar: 'x', en: 'x', note: 'y' } }));
    await assertFails(updateDoc(ref(instructor()), { title: { ar: 1, en: 'x' } }));
    await assertFails(updateDoc(ref(instructor()), { title: 'plain text' }));
    // Renaming does not open the door to other fields.
    await assertFails(updateDoc(ref(instructor()), { title: { ar: 'a', en: 'b' }, owner_id: 'teacher2' }));
  });

  test('nobody else renames it', async () => {
    const t = { title: { ar: 'x', en: 'x' } };
    await assertFails(updateDoc(doc(otherInstructor(), 'sessions', CODE), t));
    await assertFails(updateDoc(doc(student(), 'sessions', CODE), t));
    await assertFails(updateDoc(doc(nobody(), 'sessions', CODE), t));
  });
});

describe('resuming an open session', () => {
  test('the owner finds their open sessions of a course; others cannot', async () => {
    const q = (db, owner) => query(collection(db, 'sessions'),
      where('owner_id', '==', owner), where('course_id', '==', COURSE),
      where('status', '==', 'open'));
    const mine = await assertSucceeds(getDocs(q(instructor(), 'teacher')));
    if (mine.docs.map((d) => d.id).join() !== CODE) throw new Error('expected ' + CODE);
    await assertFails(getDocs(q(otherInstructor(), 'teacher')));
    await assertFails(getDocs(q(student(), 'teacher')));
  });
});

describe('course content', () => {
  test('signed-out users read nothing', async () => {
    await assertFails(getDoc(doc(nobody(), 'courses', COURSE)));
    await assertFails(getDoc(doc(nobody(), 'courses', COURSE, 'questions', 'q_ok_v1')));
  });

  test('students read approved questions only', async () => {
    await assertSucceeds(getDoc(doc(student(), 'courses', COURSE, 'questions', 'q_ok_v1')));
    await assertFails(getDoc(doc(student(), 'courses', COURSE, 'questions', 'q_draft_v1')));
  });

  test('students cannot list questions', async () => {
    await assertFails(getDocs(collection(student(), 'courses', COURSE, 'questions')));
  });

  test('students never read answer keys', async () => {
    await assertFails(getDoc(doc(student(), 'courses', COURSE, 'answer_keys', 'q_ok_v1')));
    await assertFails(getDocs(collection(student(), 'courses', COURSE, 'answer_keys')));
  });

  test('the owner reads drafts and answer keys', async () => {
    await assertSucceeds(getDocs(collection(instructor(), 'courses', COURSE, 'questions')));
    await assertSucceeds(getDoc(doc(instructor(), 'courses', COURSE, 'answer_keys', 'q_ok_v1')));
  });

  test('another instructor cannot read keys or edit the course', async () => {
    await assertFails(getDoc(doc(otherInstructor(), 'courses', COURSE, 'answer_keys', 'q_ok_v1')));
    await assertFails(setDoc(doc(otherInstructor(), 'courses', COURSE, 'questions', 'x_v1'), question('x', 'approved')));
  });

  test('students cannot write content or approve drafts', async () => {
    await assertFails(updateDoc(doc(student(), 'courses', COURSE, 'questions', 'q_draft_v1'), {
      'provenance.status': 'approved',
    }));
    await assertFails(setDoc(doc(student(), 'courses', 'mine'), { owner_id: 'student1' }));
  });

  test('the owner approves a draft', async () => {
    await assertSucceeds(updateDoc(doc(instructor(), 'courses', COURSE, 'questions', 'q_draft_v1'), {
      'provenance.status': 'approved',
    }));
  });

  test('an instructor creates a course only in their own name', async () => {
    const name = { ar: 'شبكات', en: 'Networks' };
    await assertSucceeds(setDoc(doc(otherInstructor(), 'courses', 'c2'), { owner_id: 'teacher2', name, languages: ['ar', 'en'] }));
    await assertFails(setDoc(doc(otherInstructor(), 'courses', 'c3'), { owner_id: 'teacher', name }));
  });

  test('a new course has a short {ar, en} name and no other fields', async () => {
    const db = otherInstructor();
    await assertFails(setDoc(doc(db, 'courses', 'c4'), { owner_id: 'teacher2' }));
    await assertFails(setDoc(doc(db, 'courses', 'c5'), { owner_id: 'teacher2', name: { ar: 'x'.repeat(121), en: 'N' } }));
    await assertFails(setDoc(doc(db, 'courses', 'c6'), { owner_id: 'teacher2', name: { ar: 'ش', en: 'N' }, admin: true }));
    await assertFails(setDoc(doc(student(), 'courses', 'c7'), { owner_id: 'student1', name: { ar: 'ش', en: 'N' } }));
  });

  test('the owner adds approved topics to a new course; others cannot', async () => {
    await assertSucceeds(setDoc(doc(otherInstructor(), 'courses', 'c8'), { owner_id: 'teacher2', name: { ar: 'ش', en: 'N' } }));
    const topic = { id: 'routing', name: { ar: 'التوجيه', en: 'Routing' }, prerequisites: [], provenance: { source: 'ai_draft', status: 'approved' } };
    await assertSucceeds(setDoc(doc(otherInstructor(), 'courses', 'c8', 'concepts', 'routing'), topic));
    await assertFails(setDoc(doc(instructor(), 'courses', 'c8', 'concepts', 'x'), topic));
    await assertFails(setDoc(doc(student(), 'courses', 'c8', 'concepts', 'y'), topic));
  });

  test('the owner renames a course; nothing else changes, nobody else renames', async () => {
    const ref = (db) => doc(db, 'courses', COURSE);
    await assertSucceeds(updateDoc(ref(instructor()), { name: { ar: 'قواعد البيانات', en: 'Databases' } }));
    await assertFails(updateDoc(ref(instructor()), { owner_id: 'teacher2' }));
    await assertFails(updateDoc(ref(instructor()), { name: { ar: 'ق', en: 'D', extra: 'x' } }));
    await assertFails(updateDoc(ref(instructor()), { name: { ar: 'ق', en: 'x'.repeat(121) } }));
    await assertFails(updateDoc(ref(otherInstructor()), { name: { ar: 'ق', en: 'Mine' } }));
    await assertFails(updateDoc(ref(student()), { name: { ar: 'ق', en: 'Mine' } }));
  });

  test('the owner deletes a course and what is inside it; others cannot', async () => {
    await assertFails(deleteDoc(doc(otherInstructor(), 'courses', COURSE, 'questions', 'q_ok_v1')));
    await assertFails(deleteDoc(doc(otherInstructor(), 'courses', COURSE)));
    await assertFails(deleteDoc(doc(student(), 'courses', COURSE)));
    await assertSucceeds(deleteDoc(doc(instructor(), 'courses', COURSE, 'questions', 'q_ok_v1')));
    await assertSucceeds(deleteDoc(doc(instructor(), 'courses', COURSE, 'answer_keys', 'q_ok_v1')));
    await assertSucceeds(deleteDoc(doc(instructor(), 'courses', COURSE)));
  });

  test('an instructor lists only their own courses', async () => {
    await assertSucceeds(getDocs(query(collection(instructor(), 'courses'), where('owner_id', '==', 'teacher'))));
    await assertFails(getDocs(collection(instructor(), 'courses')));
  });
});

describe('sessions', () => {
  const newSession = (owner, courseId = COURSE) => ({
    code: 'XYZ789', course_id: courseId, owner_id: owner,
    questions: [], question_keys: [], status: 'open', feedback_released: false,
  });

  test('a student who knows the code reads the session', async () => {
    await assertSucceeds(getDoc(doc(student(), 'sessions', CODE)));
  });

  test('sessions cannot be listed to guess codes', async () => {
    await assertFails(getDocs(collection(student(), 'sessions')));
    await assertFails(getDocs(query(collection(student(), 'sessions'), limit(1))));
  });

  test('only the course owner creates a session for it', async () => {
    await assertSucceeds(setDoc(doc(instructor(), 'sessions', 'XYZ789'), newSession('teacher')));
    await assertFails(setDoc(doc(otherInstructor(), 'sessions', 'XYZ789'), newSession('teacher2')));
    await assertFails(setDoc(doc(student(), 'sessions', 'XYZ789'), newSession('student1')));
  });

  test('an existing code cannot be taken over', async () => {
    await assertFails(setDoc(doc(otherInstructor(), 'sessions', CODE), newSession('teacher2')));
  });

  test('the owner closes and releases feedback; nothing else changes', async () => {
    await assertSucceeds(updateDoc(doc(instructor(), 'sessions', CODE), { status: 'closed' }));
    await assertSucceeds(updateDoc(doc(instructor(), 'sessions', CODE), { feedback_released: true }));
    await assertFails(updateDoc(doc(instructor(), 'sessions', CODE), { question_keys: ['q_draft_v1'] }));
    await assertFails(updateDoc(doc(student(), 'sessions', CODE), { status: 'closed' }));
  });

  test('sessions are never deleted from the client', async () => {
    await assertFails(deleteDoc(doc(instructor(), 'sessions', CODE)));
  });
});

describe('participants', () => {
  test('a student joins as themselves only, while open', async () => {
    await assertSucceeds(setDoc(doc(student(), 'sessions', CODE, 'participants', 'student1'), { joined_at: serverTimestamp() }));
    await assertFails(setDoc(doc(student(), 'sessions', CODE, 'participants', 'student2'), { joined_at: serverTimestamp() }));
    await closeSession();
    await assertFails(setDoc(doc(student('student3'), 'sessions', CODE, 'participants', 'student3'), { joined_at: serverTimestamp() }));
  });

  test('joining writes only the server time, nothing else', async () => {
    const ref = (uid) => doc(student(uid), 'sessions', CODE, 'participants', uid);
    await assertFails(setDoc(ref('s_extra'), { joined_at: serverTimestamp(), name: '<b>hi</b>' }));
    await assertFails(setDoc(ref('s_time'), { joined_at: new Date(0) }));
  });

  test('students cannot list other participants', async () => {
    await assertFails(getDocs(collection(student(), 'sessions', CODE, 'participants')));
  });
});

describe('responses', () => {
  const rid = (uid, q = 'q_ok') => `${uid}_${q}_v1`;

  test('a student answers a question of the session once', async () => {
    const db = student();
    await assertSucceeds(setDoc(doc(db, 'sessions', CODE, 'responses', rid('student1')), response('student1')));
    // A second write is an update and is refused.
    await assertFails(setDoc(doc(db, 'sessions', CODE, 'responses', rid('student1')), response('student1', { selected_option_id: 'b' })));
  });

  test('a student cannot answer for someone else', async () => {
    await assertFails(setDoc(doc(student(), 'sessions', CODE, 'responses', rid('student2')), response('student2')));
    await assertFails(setDoc(doc(student(), 'sessions', CODE, 'responses', rid('student2')), response('student1')));
  });

  test('questions outside the session are refused', async () => {
    await assertFails(setDoc(
      doc(student(), 'sessions', CODE, 'responses', rid('student1', 'q_draft')),
      response('student1', { question_id: 'q_draft' })));
  });

  test('answers after closing are refused', async () => {
    await closeSession();
    await assertFails(setDoc(doc(student(), 'sessions', CODE, 'responses', rid('student1')), response('student1')));
  });

  test('extra fields, bad languages and client timestamps are refused', async () => {
    const ref = doc(student(), 'sessions', CODE, 'responses', rid('student1'));
    await assertFails(setDoc(ref, response('student1', { correct: true })));
    await assertFails(setDoc(ref, response('student1', { display_language: 'fr' })));
    await assertFails(setDoc(ref, response('student1', { submitted_at: new Date(0) })));
    // No huge documents: short option IDs and written answers.
    await assertFails(setDoc(ref, response('student1', { selected_option_id: 'a'.repeat(41) })));
    await assertFails(setDoc(ref, response('student1', { free_text: 'x'.repeat(2001) })));
    await assertSucceeds(setDoc(ref, response('student1', { free_text: 'جواب قصير' })));
  });

  test('Arabic and English answers are stored the same way', async () => {
    await assertSucceeds(setDoc(doc(student('s_ar'), 'sessions', CODE, 'responses', rid('s_ar')), response('s_ar', { display_language: 'ar' })));
    await assertSucceeds(setDoc(doc(student('s_en'), 'sessions', CODE, 'responses', rid('s_en')), response('s_en', { display_language: 'en' })));
  });

  test("students read their own answer only; the owner reads all", async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), 'sessions', CODE, 'responses', rid('student2')), response('student2')));
    await assertFails(getDoc(doc(student(), 'sessions', CODE, 'responses', rid('student2'))));
    await assertFails(getDocs(collection(student(), 'sessions', CODE, 'responses')));
    await assertSucceeds(getDoc(doc(student('student2'), 'sessions', CODE, 'responses', rid('student2'))));
    await assertSucceeds(getDocs(collection(instructor(), 'sessions', CODE, 'responses')));
    await assertFails(getDocs(collection(otherInstructor(), 'sessions', CODE, 'responses')));
  });
});

describe('feedback and aggregates', () => {
  beforeEach(async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), 'sessions', CODE, 'feedback', 'student1'), { concepts: [] }));
  });

  test('a student sees their feedback only after release', async () => {
    await assertFails(getDoc(doc(student(), 'sessions', CODE, 'feedback', 'student1')));
    await updateDoc(doc(instructor(), 'sessions', CODE), { feedback_released: true });
    await assertSucceeds(getDoc(doc(student(), 'sessions', CODE, 'feedback', 'student1')));
    await assertFails(getDoc(doc(student('student2'), 'sessions', CODE, 'feedback', 'student1')));
  });

  test('aggregates are for the owner only', async () => {
    await assertSucceeds(setDoc(doc(instructor(), 'sessions', CODE, 'aggregates', 'summary'), { n: 1 }));
    await assertFails(getDoc(doc(student(), 'sessions', CODE, 'aggregates', 'summary')));
  });
});

describe('personal profiles', () => {
  const consent = () => ({
    consent_version: 1,
    consented_at: serverTimestamp(),
    created_at: serverTimestamp(),
  });
  const saved = (overrides = {}) => ({
    course_id: COURSE,
    title: { ar: 'المفاتيح', en: 'Keys' },
    concepts: [{ id: 'primary_key', state: 'emerging', attempts: 2, correct: 1 }],
    added_at: serverTimestamp(),
    ...overrides,
  });
  const release = () =>
    env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await updateDoc(doc(db, 'sessions', CODE), { status: 'closed', feedback_released: true });
      await setDoc(doc(db, 'sessions', CODE, 'feedback', 'student1'), { concepts: [] });
    });

  test('an anonymous student cannot create a profile', async () => {
    await assertFails(setDoc(doc(student(), 'profiles', 'student1'), consent()));
  });

  test('a linked student creates, reads and deletes only their own', async () => {
    await assertSucceeds(setDoc(doc(linked(), 'profiles', 'student1'), consent()));
    await assertSucceeds(getDoc(doc(linked(), 'profiles', 'student1')));
    await assertFails(getDoc(doc(linked('student2'), 'profiles', 'student1')));
    await assertFails(setDoc(doc(linked('student2'), 'profiles', 'student1'), consent()));
    await assertSucceeds(deleteDoc(doc(linked(), 'profiles', 'student1')));
  });

  test('only the consent record, with the server time', async () => {
    await assertFails(setDoc(doc(linked(), 'profiles', 'student1'), { ...consent(), name: 'Sara' }));
    await assertFails(setDoc(doc(linked(), 'profiles', 'student1'),
      { ...consent(), consented_at: new Date(2020, 1, 1) }));
  });

  test('a name and a preset picture, without touching the consent', async () => {
    await setDoc(doc(linked(), 'profiles', 'student1'), consent());
    const ref = doc(linked(), 'profiles', 'student1');
    await assertSucceeds(updateDoc(ref, { display_name: 'سارة', avatar: 3 }));
    await assertFails(updateDoc(ref, { display_name: 'x'.repeat(41) }));
    await assertFails(updateDoc(ref, { avatar: 12 }));
    await assertFails(updateDoc(ref, { avatar: 'https://example.com/me.png' }));
    // The consent time cannot be changed along with the name.
    await assertFails(updateDoc(ref, { display_name: 'Sara', consented_at: new Date(2020, 1, 1) }));
    await assertFails(updateDoc(doc(linked('student2'), 'profiles', 'student1'), { display_name: 'x' }));
    await assertFails(getDoc(doc(instructor(), 'profiles', 'student1')));
  });

  test('instructors cannot read profiles, and nobody can list them', async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), 'profiles', 'student1'), { consent_version: 1 }));
    await assertFails(getDoc(doc(instructor(), 'profiles', 'student1')));
    await assertFails(getDocs(collection(instructor(), 'profiles')));
    await assertFails(getDocs(collection(linked(), 'profiles')));
    await assertFails(getDocs(collection(instructor(), 'profiles', 'student1', 'sessions')));
  });

  test('a session is saved only once its feedback is released for that student', async () => {
    await setDoc(doc(linked(), 'profiles', 'student1'), consent());
    await assertFails(setDoc(doc(linked(), 'profiles', 'student1', 'sessions', CODE), saved()));
    await release();
    await assertSucceeds(setDoc(doc(linked(), 'profiles', 'student1', 'sessions', CODE), saved()));
    await assertSucceeds(getDocs(collection(linked(), 'profiles', 'student1', 'sessions')));
    // Not edited afterwards; removed by the student.
    await assertFails(updateDoc(doc(linked(), 'profiles', 'student1', 'sessions', CODE), { concepts: [] }));
    await assertSucceeds(deleteDoc(doc(linked(), 'profiles', 'student1', 'sessions', CODE)));
  });

  test('a saved session keeps a copy of the feedback (a map only)', async () => {
    await setDoc(doc(linked(), 'profiles', 'student1'), consent());
    await release();
    const ref = doc(linked(), 'profiles', 'student1', 'sessions', CODE);
    await assertFails(setDoc(ref, { ...saved(), feedback: 'not a map' }));
    await assertSucceeds(setDoc(ref, { ...saved(), feedback: { language: 'ar', concepts: [], recommendations: [] } }));
  });

  test('no session without feedback for this student, a profile, or the right course', async () => {
    await release();
    // No profile (no consent) yet.
    await assertFails(setDoc(doc(linked(), 'profiles', 'student1', 'sessions', CODE), saved()));
    await setDoc(doc(linked(), 'profiles', 'student1'), consent());
    await assertFails(setDoc(doc(linked(), 'profiles', 'student1', 'sessions', CODE),
      saved({ course_id: 'other_course' })));
    await assertFails(setDoc(doc(linked(), 'profiles', 'student1', 'sessions', CODE),
      saved({ extra: true })));
    // Another student with no feedback in this session.
    await setDoc(doc(linked('student2'), 'profiles', 'student2'), consent());
    await assertFails(setDoc(doc(linked('student2'), 'profiles', 'student2', 'sessions', CODE), saved()));
  });

  describe('handover from another browser', () => {
    // student1 answered in this browser (anonymous); their Google account
    // already has a profile under 'student9' from another browser.
    const handover = (overrides = {}) => ({
      session_id: CODE, from_uid: 'student1', created_at: serverTimestamp(), ...overrides,
    });
    const profile9 = () => setDoc(doc(linked('student9'), 'profiles', 'student9'), consent());

    test('the browser with feedback writes a handover; nobody reads it', async () => {
      await assertFails(setDoc(doc(student(), 'profile_handovers', 'h1'), handover()));  // not released
      await release();
      await assertSucceeds(setDoc(doc(student(), 'profile_handovers', 'h1'), handover()));
      await assertFails(getDoc(doc(student(), 'profile_handovers', 'h1')));
      await assertFails(getDoc(doc(linked('student9'), 'profile_handovers', 'h1')));
      await assertFails(getDocs(collection(linked('student9'), 'profile_handovers')));
      await assertFails(updateDoc(doc(student(), 'profile_handovers', 'h1'), { session_id: 'X' }));
      // Only for itself, only where it has feedback, only these fields.
      await assertFails(setDoc(doc(student('student2'), 'profile_handovers', 'h2'), handover()));
      await assertFails(setDoc(doc(student('student2'), 'profile_handovers', 'h2'),
        handover({ from_uid: 'student2' })));
      await assertFails(setDoc(doc(student(), 'profile_handovers', 'h3'), handover({ extra: 1 })));
      await assertFails(setDoc(doc(nobody(), 'profile_handovers', 'h4'), handover()));
    });

    test('the existing profile adds that session with the handover', async () => {
      await release();
      await profile9();
      await assertFails(setDoc(doc(linked('student9'), 'profiles', 'student9', 'sessions', CODE), saved()));
      await setDoc(doc(student(), 'profile_handovers', 'h1'), handover());
      await assertFails(setDoc(doc(linked('student9'), 'profiles', 'student9', 'sessions', CODE),
        saved({ handover_id: 'nope' })));
      await assertSucceeds(setDoc(doc(linked('student9'), 'profiles', 'student9', 'sessions', CODE),
        saved({ handover_id: 'h1' })));
    });

    test('not for another session, and not after 10 minutes', async () => {
      await release();
      await profile9();
      await env.withSecurityRulesDisabled(async (ctx) => {
        const db = ctx.firestore();
        await setDoc(doc(db, 'sessions', 'OTHER1'), { course_id: COURSE, feedback_released: true });
        await setDoc(doc(db, 'profile_handovers', 'old'),
          { session_id: CODE, from_uid: 'student1', created_at: new Date(Date.now() - 11 * 60 * 1000) });
      });
      await setDoc(doc(student(), 'profile_handovers', 'h1'), handover());
      await assertFails(setDoc(doc(linked('student9'), 'profiles', 'student9', 'sessions', 'OTHER1'),
        saved({ handover_id: 'h1' })));
      await assertFails(setDoc(doc(linked('student9'), 'profiles', 'student9', 'sessions', CODE),
        saved({ handover_id: 'old' })));
    });
  });

  test('a linked student still joins and answers as before', async () => {
    await assertSucceeds(setDoc(doc(linked(), 'sessions', CODE, 'participants', 'student1'),
      { joined_at: serverTimestamp() }));
  });
});

// ---------------------------------------------------- private follow-ups
describe('private follow-up ("test my understanding again")', () => {
  const ATTEMPT = `student1_${CODE}`;
  const attempt = (overrides = {}) => ({
    owner_id: 'student1',
    session_id: CODE,
    course_id: COURSE,
    concept_ids: ['primary_key'],
    question_keys: ['q_new_v1'],
    language: 'en',
    status: 'in_progress',
    created_at: serverTimestamp(),
    ...overrides,
  });
  const answer = (option = 'a') => ({
    question_id: 'q_new', question_version: 1, selected_option_id: option,
    answered_at: serverTimestamp(),
  });
  const grade = (correct, concepts = ['primary_key']) => ({
    correct, concept_ids: concepts, graded_at: serverTimestamp(),
  });

  // Released feedback for student1 only, and a new question (key: b).
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'courses', COURSE, 'questions', 'q_new_v1'), question('q_new', 'approved'));
      await setDoc(doc(db, 'courses', COURSE, 'answer_keys', 'q_new_v1'), {
        question_id: 'q_new', question_version: 1, correct_option_id: 'b',
      });
      await updateDoc(doc(db, 'sessions', CODE), { status: 'closed', feedback_released: true });
      await setDoc(doc(db, 'sessions', CODE, 'feedback', 'student1'), {
        language: 'en', concepts: [], review_concept_ids: ['primary_key'],
        reassessment_question_keys: ['q_new_v1'],
      });
    });
  });

  const start = async () => {
    const db = student('student1');
    await assertSucceeds(setDoc(doc(db, 'followups', ATTEMPT), attempt()));
    return db;
  };

  test('students still cannot list the question bank, nor read keys', async () => {
    const db = student('student1');
    await assertFails(getDocs(query(collection(db, 'courses', COURSE, 'questions'),
      where('provenance.status', '==', 'approved'))));
    await assertFails(getDocs(collection(db, 'courses', COURSE, 'questions')));
    // A reserved question is opened by its ID, as any approved question.
    await assertSucceeds(getDoc(doc(db, 'courses', COURSE, 'questions', 'q_new_v1')));
    await assertFails(getDoc(doc(db, 'courses', COURSE, 'answer_keys', 'q_new_v1')));
  });

  test('only the questions reserved for this student', async () => {
    const db = student('student1');
    // q_ok was asked in the session and is not reserved.
    await assertFails(setDoc(doc(db, 'followups', ATTEMPT), attempt({ question_keys: ['q_ok_v1'] })));
    await assertFails(setDoc(doc(db, 'followups', ATTEMPT),
      attempt({ question_keys: ['q_new_v1', 'q_ok_v1'] })));
    // Feedback published before the feature: nothing reserved.
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), 'sessions', CODE, 'feedback', 'student1'),
        { language: 'en', concepts: [], review_concept_ids: ['primary_key'] }));
    await assertFails(setDoc(doc(db, 'followups', ATTEMPT), attempt()));
  });

  test('the attempt: own, eligible concepts only, one per session', async () => {
    const db = student('student1');
    await assertFails(setDoc(doc(db, 'followups', ATTEMPT), attempt({ concept_ids: ['sql_join'] })));
    await assertFails(setDoc(doc(db, 'followups', ATTEMPT), attempt({ concept_ids: [] })));
    await assertFails(setDoc(doc(db, 'followups', `student1_OTHER`), attempt()));
    await assertFails(setDoc(doc(db, 'followups', ATTEMPT), attempt({ status: 'finished' })));
    await assertSucceeds(setDoc(doc(db, 'followups', ATTEMPT), attempt()));
    // A second press: refused, the first one stays.
    await assertFails(setDoc(doc(db, 'followups', ATTEMPT), attempt()));
    await assertSucceeds(getDoc(doc(db, 'followups', ATTEMPT)));
    // Another student cannot make one for student1, nor one of their own
    // without feedback.
    await assertFails(setDoc(doc(student('student2'), 'followups', ATTEMPT), attempt()));
    await assertFails(setDoc(doc(student('student2'), 'followups', `student2_${CODE}`),
      attempt({ owner_id: 'student2' })));
    // Nobody lists attempts.
    await assertFails(getDocs(collection(db, 'followups')));
  });

  test('a missing attempt can be checked by its owner only', async () => {
    await assertSucceeds(getDoc(doc(student('student1'), 'followups', ATTEMPT)));
    await assertFails(getDoc(doc(student('student2'), 'followups', ATTEMPT)));
  });

  test('answers: once, only questions of the attempt, only the owner', async () => {
    const db = await start();
    await assertFails(setDoc(doc(student('student2'), 'followups', ATTEMPT, 'answers', 'q_new_v1'), answer()));
    await assertFails(setDoc(doc(db, 'followups', ATTEMPT, 'answers', 'q_ok_v1'),
      { ...answer(), question_id: 'q_ok' }));
    await assertSucceeds(setDoc(doc(db, 'followups', ATTEMPT, 'answers', 'q_new_v1'), answer('a')));
    // Changing it is refused.
    await assertFails(setDoc(doc(db, 'followups', ATTEMPT, 'answers', 'q_new_v1'), answer('b')));
    await assertFails(deleteDoc(doc(db, 'followups', ATTEMPT, 'answers', 'q_new_v1')));
  });

  test('grades: only the answer key\'s result is accepted', async () => {
    const db = await start();
    const g = doc(db, 'followups', ATTEMPT, 'grades', 'q_new_v1');
    // No answer yet: no grade.
    await assertFails(setDoc(g, grade(true)));
    await assertSucceeds(setDoc(doc(db, 'followups', ATTEMPT, 'answers', 'q_new_v1'), answer('a')));
    // 'a' is wrong (key: b): "correct" is refused, wrong concepts too.
    await assertFails(setDoc(g, grade(true)));
    await assertFails(setDoc(g, grade(false, ['sql_join'])));
    await assertSucceeds(setDoc(g, grade(false)));
    // Never changed afterwards.
    await assertFails(setDoc(g, grade(true)));
    await assertFails(deleteDoc(g));
    // The owner reads their own grades; nobody else does.
    await assertSucceeds(getDocs(collection(db, 'followups', ATTEMPT, 'grades')));
    await assertFails(getDocs(collection(student('student2'), 'followups', ATTEMPT, 'grades')));
  });

  test('a right answer is graded right', async () => {
    const db = await start();
    await assertSucceeds(setDoc(doc(db, 'followups', ATTEMPT, 'answers', 'q_new_v1'), answer('b')));
    await assertFails(setDoc(doc(db, 'followups', ATTEMPT, 'grades', 'q_new_v1'), grade(false)));
    await assertSucceeds(setDoc(doc(db, 'followups', ATTEMPT, 'grades', 'q_new_v1'), grade(true)));
  });

  test('options cannot be tried with an answer and its grade in one batch', async () => {
    const db = await start();
    const batch = writeBatch(db);
    batch.set(doc(db, 'followups', ATTEMPT, 'answers', 'q_new_v1'), answer('b'));
    batch.set(doc(db, 'followups', ATTEMPT, 'grades', 'q_new_v1'), grade(true));
    await assertFails(batch.commit());
  });

  test('finished: once, and no more answers', async () => {
    const db = await start();
    await assertFails(updateDoc(doc(db, 'followups', ATTEMPT), { concept_ids: ['primary_key', 'x'] }));
    await assertSucceeds(updateDoc(doc(db, 'followups', ATTEMPT),
      { status: 'finished', finished_at: serverTimestamp() }));
    await assertFails(setDoc(doc(db, 'followups', ATTEMPT, 'answers', 'q_new_v1'), answer('b')));
    await assertFails(updateDoc(doc(db, 'followups', ATTEMPT),
      { status: 'in_progress' }));
  });

  test('the instructor sees none of it', async () => {
    const db = await start();
    await assertSucceeds(setDoc(doc(db, 'followups', ATTEMPT, 'answers', 'q_new_v1'), answer('b')));
    await assertSucceeds(setDoc(doc(db, 'followups', ATTEMPT, 'grades', 'q_new_v1'), grade(true)));
    const t = instructor();
    await assertFails(getDoc(doc(t, 'followups', ATTEMPT)));
    await assertFails(getDocs(collection(t, 'followups')));
    await assertFails(getDocs(collection(t, 'followups', ATTEMPT, 'answers')));
    await assertFails(getDocs(collection(t, 'followups', ATTEMPT, 'grades')));
    // The original feedback is untouched by the follow-up.
    const fb = await assertSucceeds(getDoc(doc(t, 'sessions', CODE, 'feedback', 'student1')));
    if (JSON.stringify(fb.data().review_concept_ids) !== '["primary_key"]') {
      throw new Error('original feedback changed');
    }
  });
});

describe('ai reports', () => {
  const report = (extra = {}) => ({
    feature: 'question_drafting', problem: 'busy', role: 'instructor',
    language: 'ar', created_at: serverTimestamp(), ...extra,
  });

  test('anyone signed in sends a report; nobody reads it from the app', async () => {
    const ref = doc(collection(student(), 'ai_reports'));
    await assertSucceeds(setDoc(ref, report({ role: 'student', comment: 'كان بطيء', detail: '503' })));
    await assertSucceeds(setDoc(doc(collection(instructor(), 'ai_reports')), report()));
    await assertFails(setDoc(doc(collection(nobody(), 'ai_reports')), report()));
    await assertFails(getDoc(ref));
    await assertFails(getDoc(doc(instructor(), 'ai_reports', ref.id)));
    await assertFails(getDocs(collection(instructor(), 'ai_reports')));
    await assertFails(updateDoc(ref, { comment: 'x' }));
    await assertFails(deleteDoc(ref));
  });

  test('a report holds only its fields, within size', async () => {
    const add = (r) => setDoc(doc(collection(student(), 'ai_reports')), r);
    await assertFails(add(report({ uid: 'student1' })));
    await assertFails(add(report({ role: 'admin' })));
    await assertFails(add(report({ comment: 'x'.repeat(1001) })));
    await assertFails(add(report({ detail: 'x'.repeat(601) })));
    await assertFails(add(report({ created_at: new Date(0) })));
    const { feature, ...noFeature } = report();
    await assertFails(add(noFeature));
  });
});

describe('course file texts', () => {
  const text = (extra = {}) => ({
    name: 'chapter2.pptx', kind: 'pptx', text: 'Slide 1:\nKeys', truncated: false,
    created_at: serverTimestamp(), ...extra,
  });
  const col = (db) => collection(db, 'courses', COURSE, 'material_texts');

  test('only the course owner keeps, reads and deletes a file text', async () => {
    const ref = doc(col(instructor()));
    await assertSucceeds(setDoc(ref, text()));
    await assertSucceeds(getDocs(col(instructor())));
    await assertFails(getDocs(col(otherInstructor())));
    await assertFails(getDoc(doc(student(), 'courses', COURSE, 'material_texts', ref.id)));
    await assertFails(setDoc(doc(col(otherInstructor())), text()));
    await assertFails(setDoc(doc(col(student())), text()));
    await assertFails(updateDoc(ref, { text: 'changed' }));
    await assertFails(deleteDoc(doc(otherInstructor(), 'courses', COURSE, 'material_texts', ref.id)));
    await assertSucceeds(deleteDoc(ref));
  });

  test('a file text holds only its fields, within size, at the server time', async () => {
    const add = (t) => setDoc(doc(col(instructor())), t);
    await assertFails(add(text({ owner_uid: 'teacher' })));
    await assertFails(add(text({ kind: 'exe' })));
    await assertFails(add(text({ text: 'x'.repeat(300001) })));
    await assertFails(add(text({ created_at: new Date(Date.now() + 864e5 * 30) })));
    const { truncated, ...noFlag } = text();
    await assertFails(add(noFlag));
  });
});

