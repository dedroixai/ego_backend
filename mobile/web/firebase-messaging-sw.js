// Firebase Cloud Messaging service worker for Flutter Web.
//
// The `firebase_messaging` plugin always tries to register a service
// worker at this exact path/scope when running on web, regardless of
// whether background push is actually used yet - without this file, the
// dev server falls back to serving index.html for the request, which is
// what produced the "unsupported MIME type ('text/html')" registration
// error. Config below is this project's real Firebase Web app config
// (see lib/firebase_options.dart's `web` FirebaseOptions) - a service
// worker runs in its own JS context, so it can't reuse the Dart app's
// bootstrapping and needs its own firebase.initializeApp() call.
importScripts("https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js");
importScripts("https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js");

firebase.initializeApp({
  apiKey: "AIzaSyC6C5nCCkGwW6TxXTEtYPz1CN5yNO2O5XQ",
  appId: "1:273636125291:web:e8453fcbc5099bf814df2e",
  messagingSenderId: "273636125291",
  projectId: "mvpp-5903b",
  authDomain: "mvpp-5903b.firebaseapp.com",
  storageBucket: "mvpp-5903b.firebasestorage.app",
});

// Registering this alone makes the SDK show an OS notification for any
// background push that includes a `notification` payload - no custom
// onBackgroundMessage handler needed for that default behavior.
firebase.messaging();
