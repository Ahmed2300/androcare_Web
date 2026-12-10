import * as admin from "firebase-admin";

// Initialize admin with custom databaseId
admin.initializeApp();
// Firestore access must use getFirestore(admin.app(), "elajtech") in modules.

export { expirePackages } from "./expire_packages";
