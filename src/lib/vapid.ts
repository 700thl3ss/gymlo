import webpush from "web-push";
import { VAPID_PUBLIC_KEY } from "./vapid-client";

let initialized = false;

export function getWebPush(): typeof webpush | null {
  const privateKey = process.env.VAPID_PRIVATE_KEY;
  const subject = process.env.VAPID_SUBJECT || "mailto:support@gymlo.app";

  if (!VAPID_PUBLIC_KEY || !privateKey) {
    return null;
  }

  if (!initialized) {
    webpush.setVapidDetails(subject, VAPID_PUBLIC_KEY, privateKey);
    initialized = true;
  }

  return webpush;
}

export { webpush, VAPID_PUBLIC_KEY };
