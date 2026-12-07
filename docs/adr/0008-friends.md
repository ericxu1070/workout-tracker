# 8. Friends share only what both accepted, through friend codes

Status: Accepted

## Context

Friends see each other's lift summaries. Codes are typed by hand, read aloud, and must not be guessable; nothing may leak before both sides accept.

## Decision

- Requests go only through `request_friend` with a code; no one inserts friendship rows directly.
- Codes are read forgivingly: case, separators, and O, I, L as 0, 1, 1. The alphabet leaves out look-alikes such as U. The app accepts a code as it shows it (dash, lower case) and as a friend reads it out (lower case, a space, an O for a 0).
- Guessing is limited to 10 misses an hour, after which every lookup is refused, even for a real code. At most 20 unanswered outgoing requests per user.
- Privacy: a pending request shares nothing either way. The addressee sees the requester's name; the requester sees nothing until acceptance, so the app keeps the code it sent to and labels the outgoing request with it (exactly one new request is this one). A stranger reads no lifts, names or codes. Removing a friend stops sharing at once in both directions.
- Someone whose name cannot be read (an account just deleted) is left out until the next refresh.
- The feed is ordered, paged, and capped at 1,000 rows a request by the Data API, so clients must page.
- Display names: a right-to-left name sits in a Unicode isolate so the sentence after it keeps its order, and length counts code points.
- Matchups: a tied lift is the closest of all unless every lift is tied; for assisted lifts less help is better.
- Weeks drawn from ten thousand rows over 27 years must still come to 52, quickly.
- The friend-code field shows capitals but keeps the value as typed, because changing the value under the keyboard drops fast keys. The request sheet keeps one ask for its whole life, and once sent it slides away still busy rather than offering its button again.

## Consequences

The server, not the client, enforces every privacy rule; client tests against the local stack check the same rules end to end.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/account/Social.kt`
- `app/src/main/java/dev/gzclp/tracker/account/SocialModel.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Social.kt`
- `app/src/test/java/dev/gzclp/tracker/account/LocalStackTest.kt`
- `app/src/test/java/dev/gzclp/tracker/account/SocialModelTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/SocialLogicTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/SocialShots.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/SocialAppTest.kt`
- `supabase/smoke.sh`
- `supabase/tests/friendships_test.sql`
