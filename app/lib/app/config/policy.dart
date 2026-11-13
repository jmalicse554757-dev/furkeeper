/// The Privacy Policy and Terms version the app asks users to accept.
///
/// It is also the consent document id, `users/{uid}/consents/{version}`,
/// so it must match the Rules id format `^[A-Za-z0-9._-]{1,40}$`.
/// Changing it sends every user back to the Consent screen (BR-05).
const String kPolicyVersion = '2026-11-12';
