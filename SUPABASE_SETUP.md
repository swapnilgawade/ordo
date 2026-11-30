# Setting up Supabase for Ordo

Do these once in the [Supabase dashboard](https://supabase.com/dashboard) for
the Ordo project. Steps 1 to 3 are needed for sign-in and sync. Step 4 is
only for Google and Apple sign-in.

## 1. Create the database tables

1. Open **SQL Editor** and click **New query**.
2. Paste the whole of `supabase/migrations/20261130000000_init.sql`.
3. Click **Run**. It should finish with "Success. No rows returned".

This creates the `lists`, `items` and `share_links` tables, the privacy rules
(each person can only see and change their own lists), the `get_shared_list`
function used by share links, and the private `photos` storage bucket.

## 2. Make sign-in emails contain a code

The app asks for a 6-digit code rather than a link, so it works the same on
phones, desktop and the web.

1. Go to **Authentication → Emails → Templates**, open **Magic Link**.
2. Replace the body with something like:

   ```html
   <h2>Your Ordo sign-in code</h2>
   <p>Enter this code in Ordo: <strong>{{ .Token }}</strong></p>
   <p>It expires in one hour. If you didn't ask for it, ignore this email.</p>
   ```
3. Do the same for **Confirm signup**, so first-time sign-ups also get a code.
4. Save.

Supabase's built-in email sender only allows a few emails an hour. Before
launch, add your own email provider under **Authentication → Emails → SMTP
Settings**.

## 3. Allow the app's return addresses

Under **Authentication → URL Configuration**:

- **Site URL**: the web address of Ordo once it's live (for now,
  `http://localhost:3000` is fine).
- **Redirect URLs**: add `app.ordo://login-callback` and
  `http://localhost:*/**`.

## 4. Google and Apple sign-in (optional for now)

These need accounts with Google and Apple, so the app's buttons won't work
until they're set up. Email sign-in works without them.

- **Google:** in Google Cloud Console, create an OAuth client (type "Web
  application") with the redirect URI shown under **Authentication →
  Providers → Google** in Supabase. Paste its client ID and secret into that
  Supabase page and turn it on.
- **Apple:** needs the paid Apple Developer account. Create a Services ID and
  a key, then fill in **Authentication → Providers → Apple**. Supabase's page
  links to the exact steps.

Google and Apple sign-in work on iOS, Android, macOS and the web. On Windows
and Linux, use email sign-in.

## Checking it worked

Run the app, open the account icon on the home screen, sign in with your
email and the code, then make a list. It should appear under **Table Editor →
lists** within a few seconds.
