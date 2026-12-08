// OPTIONAL push notifications (FCM). Requires the Firebase Blaze (pay-as-you-go) plan.
// The app already works without it: it uses local notifications for reminders and for the barber while the app runs.
const { onDocumentCreated, onDocumentUpdated } = require('firebase-functions/v2/firestore');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
initializeApp();

const REGION = 'europe-west1';
const hhmm = (m) => `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;

async function push(uid, title, body) {
  const token = (await getFirestore().doc(`users/${uid}`).get()).get('fcmToken');
  if (token) await getMessaging().send({ token, notification: { title, body }, android: { priority: 'high' } });
}

// New booking -> notify the barber
exports.onBooking = onDocumentCreated({ document: 'appointments/{id}', region: REGION }, (e) => {
  const a = e.data.data();
  return push(a.ownerId, 'Dourak • دورك', `${a.customerName} — ${a.date} ${hhmm(a.startMin)}`);
});

// Barber accepts / rejects -> notify the customer
exports.onStatus = onDocumentUpdated({ document: 'appointments/{id}', region: REGION }, (e) => {
  const b = e.data.before.data();
  const a = e.data.after.data();
  if (b.status === a.status) return null;
  if (a.status === 'confirmed') return push(a.customerId, a.shopName, `✓ ${a.date} ${hhmm(a.startMin)}`);
  if (a.status === 'rejected') return push(a.customerId, a.shopName, `✗ ${a.date} ${hhmm(a.startMin)}`);
  return null;
});
