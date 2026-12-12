# FreeVoice integration branch

This branch combines the most complete existing iOS implementation from PRs #10–#12 with the green dashboard direction from PR #13 and the participant-scoped Supabase schema from PR #14.

## Included

- Phone-number OTP authentication using Supabase Auth.
- Existing nearby iPhone calls using MultipeerConnectivity.
- WebRTC audio peer-connection and call coordinator.
- Supabase-backed call invitations, accept/reject state, SDP, ICE candidates, and hangup signals.
- iPhone contact lookup with explicit permission and opt-in matching against verified FreeVoice accounts.
- SMS invitations through the native iOS Messages composer.
- Green dashboard with Home, Calls, Contacts, and More tabs.
- Full-screen iPhone presentation.
- Supabase configuration pointed at the selected FreeVoice project.

## Backend alignment

The iOS signaling client now uses the schema in `20261211202038_freevoice_accounts_contacts_and_call_signaling.sql`:

- `call_sessions.id` is the shared UUID call identifier.
- `call_sessions` INSERT creates an incoming invitation.
- `call_sessions.status` UPDATE carries accepted/rejected state.
- `call_signals` stores SDP, ICE, and hangup messages in its JSONB payload.

The `call_sessions` and `call_signals` tables are enabled in the `supabase_realtime` publication by migration `20261212140609_enable_call_sessions_and_signals_realtime.sql`. That publication change has been applied to the selected Supabase project and verified.

## Important limits before calling this production-ready

1. **TURN is not configured yet.** The app includes Google STUN and supports private TURN values injected through Info.plist keys `FreeVoiceTURNURLs`, `FreeVoiceTURNUsername`, and `FreeVoiceTURNCredential`. Without a working TURN relay, some carrier/NAT/firewall combinations will fail to connect.
2. **Background incoming calls are not implemented.** APNs push delivery and CallKit integration are still required when the app is suspended or closed.
3. **Two-device testing is still required.** A successful CI compile does not prove that two accounts can complete a call and hear audio in both directions across separate networks.
4. **Phone OTP needs provider configuration.** Supabase Phone Auth must have a working SMS provider and suitable rate limits configured.
5. **SMS is user-confirmed.** iOS opens the native Messages composer; third-party apps cannot silently send arbitrary carrier SMS.

## Validation checklist

- [ ] CI build succeeds for this branch.
- [ ] Two separate FreeVoice accounts can sign in by SMS OTP.
- [ ] Both accounts can discover each other through the opt-in contact matching flow.
- [ ] Internet call invitation, accept, reject, SDP, ICE, hangup all work.
- [ ] Bidirectional audio works over Wi-Fi to mobile data and across different networks.
- [ ] TURN relay works on restrictive NAT/mobile networks.
- [ ] Nearby MultipeerConnectivity calls still work.
- [ ] Native SMS invitation composer opens with the expected recipient and message.
- [ ] Full-screen layout is verified on a physical iPhone.
- [ ] APNs/CallKit added and tested before claiming background incoming-call support.

This branch is intentionally separate from `main`; it does not change the installed app until reviewed, tested, and merged.
