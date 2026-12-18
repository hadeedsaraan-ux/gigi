# 💌 Tiny Pager

Claim a number, send tiny messages and emojis to other numbers. No accounts. Your number lives in your browser's local storage.

## Try it right now
Open `index.html` in a browser. With no config it runs in **demo mode** (messages only work inside one browser).

## Make it live (5 minutes, free)
1. Create a free project at [supabase.com](https://supabase.com).
2. Open **SQL Editor**, paste all of `schema.sql`, and run it.
3. Go to **Project Settings → API** and copy the **Project URL** and the **anon / publishable key**.
4. Paste them into the top of the `<script>` in `index.html`:
   ```js
   const SUPABASE_URL = "https://xxxx.supabase.co";
   const SUPABASE_ANON_KEY = "your-anon-key";
   ```
   (The anon key is meant to be public. The tables are locked and only the SQL functions are callable.)
5. Deploy: push to GitHub and enable **GitHub Pages**, or drag the folder into Netlify / Vercel / Cloudflare Pages.

## How it works
- Claiming creates a random secret in the browser. Only its SHA-256 hash is stored in the database.
- Only the browser holding the secret can read that number's inbox or send from it.
- Clear your site data and the number is lost. Numbers untouched for 30 days become claimable again.
- Messages are max 140 chars, with a 20 per minute rate limit per number.
