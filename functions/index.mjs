import { Readable } from 'node:stream';
import { onRequest } from 'firebase-functions/v2/https';
import { onDocumentUpdated } from 'firebase-functions/v2/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { defineSecret, defineString } from 'firebase-functions/params';
import { initializeApp } from 'firebase-admin/app';
const region = "asia-southeast2";
const projectId = process.env.GCLOUD_PROJECT || "papikost-913c2";
const baseUrl = "https://" + region + "-" + projectId + ".cloudfunctions.net/api";
const secret = defineSecret("CLOUDINARY_API_SECRET");
const gemini = defineSecret("GEMINI_API_KEY");
const cloud = defineString("CLOUDINARY_CLOUD_NAME", {default:"u4uspioj"});
const key = defineSecret("CLOUDINARY_API_KEY");
initializeApp({projectId});
let pendingHandler;
export const api = onRequest({region, cors:true, secrets:[secret,key,gemini], timeoutSeconds:90, memory:"512MiB", maxInstances:10}, async (req,res) => {
  process.env.CLOUDINARY_CLOUD_NAME = cloud.value();
  pendingHandler ??= import("./runtime.mjs").then(m => m.createHandler({baseUrl,projectId}));
  const handle = await pendingHandler;
  // Functions Framework has already consumed the stream. Preserve the original bytes.
  const input = Readable.from(req.rawBody?.length ? [req.rawBody] : []);
  return handle(Object.assign(input,{method:req.method, headers:req.headers, url:"/api"+req.url}),res);
});
export const releaseExpired = onSchedule({region, schedule:"every 60 minutes", timeZone:"Asia/Jakarta", retryCount:2}, async () => {
  const {getFirestore} = await import("firebase-admin/firestore");
  const {releaseExpiredBookings} = await import("./bookings.mjs");
  const result = await releaseExpiredBookings(getFirestore());
  if (result.failures.length) throw new Error("Lease release incomplete");
});

export const notifySoloDecision = onDocumentUpdated({
  document: 'reservations/{id}', region, retry: true,
}, async event => {
  const before = event.data?.before.data(), after = event.data?.after.data();
  if (before?.status !== 'PENDING' || !after || !['APPROVED','REJECTED'].includes(after.status)) return;
  const {getFirestore, FieldValue} = await import('firebase-admin/firestore');
  const id = 'solo-decision-' + event.params.id;
  const decision = after.status === 'APPROVED' ? 'disetujui' : 'ditolak';
  const ref = getFirestore().collection('notifications').doc(id);
  try {
    await ref.create({id, recipientUid:after.renterId, referenceId:event.params.id,
      type:'STATUS_BOOKING', title:'Pengajuan sewa ' + decision, message:after.kostName + ' ' + decision + ' oleh pemilik.',
      isRead:false, createdAt:FieldValue.serverTimestamp()});
  } catch (error) {
    if (error.code !== 6 && error.code !== 'already-exists') throw error;
  }
});
