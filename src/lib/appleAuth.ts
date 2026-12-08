// Sign in with Apple (native iOS), handed to Supabase as an ID token.
// Supabase: Authentication → Providers → Apple → "Client IDs" must list the
// bundle ID (com.mycultivate.app) — and host.exp.Exponent while testing in Expo Go.
import * as AppleAuthentication from 'expo-apple-authentication';
import * as Crypto from 'expo-crypto';
import { Platform } from 'react-native';

import { supabase } from './supabase';

/** True on iPhones/iPads that can use Sign in with Apple. */
export async function isAppleSignInAvailable(): Promise<boolean> {
  if (Platform.OS !== 'ios') return false;
  try {
    return await AppleAuthentication.isAvailableAsync();
  } catch {
    return false;
  }
}

export type AppleSignInResult = 'signed-in' | 'cancelled';

export async function signInWithApple(): Promise<AppleSignInResult> {
  // A one-time random code: Apple gets its fingerprint (SHA-256), Supabase gets
  // the code itself and checks they match, so a stolen sign-in can't be replayed.
  const rawNonce = Crypto.randomUUID();
  const hashedNonce = await Crypto.digestStringAsync(Crypto.CryptoDigestAlgorithm.SHA256, rawNonce);

  let credential: AppleAuthentication.AppleAuthenticationCredential;
  try {
    credential = await AppleAuthentication.signInAsync({
      requestedScopes: [
        AppleAuthentication.AppleAuthenticationScope.FULL_NAME,
        AppleAuthentication.AppleAuthenticationScope.EMAIL,
      ],
      nonce: hashedNonce,
    });
  } catch (e) {
    if ((e as { code?: string }).code === 'ERR_REQUEST_CANCELED') return 'cancelled';
    throw e;
  }

  if (!credential.identityToken) throw new Error('Apple did not return a sign-in token.');

  const { data, error } = await supabase.auth.signInWithIdToken({
    provider: 'apple',
    token: credential.identityToken,
    nonce: rawNonce,
  });
  if (error) throw error;

  // Apple only shares the person's name the very first time, so save it now.
  const name = [credential.fullName?.givenName, credential.fullName?.familyName]
    .filter(Boolean)
    .join(' ')
    .trim();
  const userId = data.user?.id;
  if (name && userId) {
    await supabase.auth.updateUser({ data: { display_name: name } }).catch(() => {});
    // Only fill the profile's name if it's still empty (don't overwrite a name you chose).
    await supabase
      .from('profiles')
      .update({ display_name: name })
      .eq('id', userId)
      .is('display_name', null)
      .then(
        () => {},
        () => {},
      );
  }
  return 'signed-in';
}
