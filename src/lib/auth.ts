import bcrypt from "bcryptjs";
import crypto from "crypto";
import { SignJWT, jwtVerify } from "jose";
import { cookies } from "next/headers";
import { prisma } from "./prisma";

export const SESSION_COOKIE_NAME = "gymlo_session";

let devFallbackSecret: string | null = null;
let warnedMissingSecret = false;

export function getJwtSecretString(): string {
  const envSecret = process.env.JWT_SECRET;
  if (envSecret && envSecret.trim().length > 0) {
    return envSecret;
  }
  if (process.env.NODE_ENV === "production") {
    throw new Error("JWT_SECRET environment variable is required");
  }
  if (!devFallbackSecret) {
    devFallbackSecret = crypto.randomBytes(32).toString("hex");
  }
  if (!warnedMissingSecret) {
    warnedMissingSecret = true;
    console.warn("JWT_SECRET is not set; using an ephemeral dev-only secret.");
  }
  return devFallbackSecret;
}

function getJwtSecret(): Uint8Array {
  return new TextEncoder().encode(getJwtSecretString());
}

export async function hashPassword(password: string): Promise<string> {
  const salt = await bcrypt.genSalt(10);
  return bcrypt.hash(password, salt);
}

export async function verifyPassword(password: string, hash: string): Promise<boolean> {
  return bcrypt.compare(password, hash);
}

export async function createSessionToken(payload: {
  userId: string;
  email?: string | null;
  name?: string;
}): Promise<string> {
  return new SignJWT({
    userId: payload.userId,
    email: payload.email,
    name: payload.name,
  })
    .setProtectedHeader({ alg: "HS256" })
    .setIssuedAt()
    .setExpirationTime("365d") // 1 year remember me for mobile PWA convenience
    .sign(getJwtSecret());
}

export async function verifySessionToken(token: string): Promise<{
  userId: string;
  email?: string | null;
  name?: string;
} | null> {
  try {
    const { payload } = await jwtVerify(token, getJwtSecret());
    if (!payload.userId || typeof payload.userId !== "string") {
      return null;
    }
    return {
      userId: payload.userId,
      email: (payload.email as string) || null,
      name: (payload.name as string) || undefined,
    };
  } catch {
    return null;
  }
}

export interface SessionUser {
  id: string;
  email: string | null;
  name: string;
}

/**
 * Retrieves the current authenticated user from cookies.
 * Returns null when unauthenticated.
 */
export async function getSessionUser(request?: Request): Promise<SessionUser | null> {
  let token: string | undefined;

  // 1. Try reading from Request headers if provided
  if (request) {
    const cookieHeader = request.headers.get("cookie");
    if (cookieHeader) {
      const match = cookieHeader.match(new RegExp(`(?:^|;\\s*)${SESSION_COOKIE_NAME}=([^;]*)`));
      if (match) {
        try {
          token = decodeURIComponent(match[1]);
        } catch {
          token = undefined;
        }
      }
    }
  }

  // 2. Try reading via next/headers cookies()
  if (!token) {
    try {
      const cookieStore = await cookies();
      token = cookieStore.get(SESSION_COOKIE_NAME)?.value;
    } catch {
      // Outside of request context or already streamed
    }
  }

  if (!token) {
    return null;
  }

  const payload = await verifySessionToken(token);
  if (!payload) {
    return null;
  }

  const user = await prisma.user.findUnique({
    where: { id: payload.userId },
    select: {
      id: true,
      email: true,
      name: true,
    },
  });

  return user;
}

export async function requireSessionUser(request?: Request): Promise<SessionUser | null> {
  return getSessionUser(request);
}
