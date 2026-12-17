# Deploying Network Slice 7

Follow these steps **in order**. Do not deploy the new Firestore rules before Hosting.

1. **Deploy Hosting first.**
   New clients write the required `expireAt` timestamp (+10 minutes) on signaling documents. The old Firestore rules already accept that extra field, so deploying Hosting first keeps existing and new tabs working together during rollout.

2. **Deploy `firestore.rules` second.**
   After the rules deploy, any browser tab still running the old app cannot send new WebRTC signals until it reloads (its signals do not carry `expireAt`).

3. **Configure Firestore TTL policies in the Google Cloud console.**
   - Add a TTL policy on collection group `signals`, field `expireAt`.
   - Confirm the TTL policy on collection group `relay_messages`, field `expireAt` is enabled.
   - Note: Firestore TTL deletes expired documents asynchronously after `expireAt` passes (Google documents this as typically within 24 hours), so `expireAt` marks a document for deletion as stated in the Privacy Policy.

4. **Verify abuse and billing safeguards in the Firebase / Google Cloud console.**
   - Confirm App Check is enforced for Cloud Firestore.
   - Confirm a billing budget alert is configured and active.
