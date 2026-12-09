import { OAuth2Client } from 'google-auth-library';

export interface GoogleIdentity {
  sub: string;
  email: string;
  name: string;
  emailVerified: boolean;
}

export type GoogleTokenVerifier = (idToken: string) => Promise<GoogleIdentity>;

/** Creates a verifier for Google OAuth ID tokens using the configured Web Client ID. */
export function createGoogleTokenVerifier(clientId: string): GoogleTokenVerifier {
  const client = clientId ? new OAuth2Client(clientId) : null;

  return async (idToken: string): Promise<GoogleIdentity> => {
    if (!client || !clientId) {
      throw new Error('Google Sign-In is not configured on this server (missing GOOGLE_CLIENT_ID).');
    }

    const ticket = await client.verifyIdToken({
      idToken,
      audience: clientId,
    });
    const payload = ticket.getPayload();
    if (!payload || !payload.sub || !payload.email) {
      throw new Error('Google token missing required identity claims.');
    }

    return {
      sub: payload.sub,
      email: payload.email.trim().toLowerCase(),
      name: payload.name?.trim() || payload.email.split('@')[0],
      emailVerified: Boolean(payload.email_verified),
    };
  };
}
