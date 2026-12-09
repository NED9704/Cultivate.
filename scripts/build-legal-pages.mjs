// Builds the public web pages for the Privacy Policy and Terms from
// content/legal.json (the same text the app shows), into docs/ for GitHub Pages.
// Run with:  npm run legal:web
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const legal = JSON.parse(readFileSync(join(root, 'content/legal.json'), 'utf8'));
const { details } = legal;
const outDir = join(root, 'docs');
/** The website address the pages are published at (GitHub Pages custom domain). */
const SITE_DOMAIN = 'my-cultivate.com';

const escape = (s) =>
  s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

const fill = (s) =>
  s
    .replace(/\{operator\}/g, details.operator)
    .replace(/\{email\}/g, details.email)
    .replace(/\{canton\}/g, details.canton)
    .replace(/\{minimumAge\}/g, String(details.minimumAge));

// Escaped text, with the contact email turned into a tappable link.
const text = (s) => {
  const out = escape(fill(s));
  const email = escape(details.email);
  return email.includes('@') ? out.split(email).join(`<a href="mailto:${email}">${email}</a>`) : out;
};

const styles = `
  :root { --bg:#FBF4E9; --text:#2E1A06; --soft:#6B4532; --line:#D9C4A8; --accent:#B85E00; }
  @media (prefers-color-scheme: dark) {
    :root { --bg:#261505; --text:#FBF4E9; --soft:#E6D5BE; --line:#6B4532; --accent:#D9781F; }
  }
  * { box-sizing: border-box; }
  body { margin:0; background:var(--bg); color:var(--soft); font-family:'DM Sans', system-ui, sans-serif;
         font-size:17px; line-height:1.6; }
  main { max-width:720px; margin:0 auto; padding:32px 16px 64px; }
  .logo { font-family:'Bagel Fat One', system-ui, sans-serif; font-size:40px; color:var(--text);
          text-decoration:none; }
  .logo span { color:var(--accent); }
  nav { margin:8px 0 32px; padding-bottom:12px; border-bottom:1px solid var(--line); }
  nav a { color:var(--soft); margin-right:20px; }
  h1 { color:var(--text); font-size:30px; line-height:1.2; margin:0 0 16px; }
  h2 { color:var(--text); font-size:20px; margin:32px 0 8px; }
  a { color:var(--accent); }
  ul { padding-left:22px; }
  li { margin-bottom:6px; }
  .date { margin-top:40px; font-size:15px; }
`;

function page(title, body) {
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escape(title)} · Cultivate.</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Bagel+Fat+One&family=DM+Sans:wght@400;700&display=swap" rel="stylesheet">
<style>${styles}</style>
</head>
<body>
<main>
<a class="logo" href="index.html">Cultivate<span>.</span></a>
<nav><a href="privacy.html">Privacy Policy</a><a href="terms.html">Terms of Use</a></nav>
${body}
</main>
</body>
</html>
`;
}

function documentPage(doc) {
  const sections = doc.sections
    .map((s) => {
      const blocks = s.blocks
        .map((b) =>
          b.ul ? `<ul>${b.ul.map((i) => `<li>${text(i)}</li>`).join('')}</ul>` : `<p>${text(b.p)}</p>`,
        )
        .join('\n');
      return `<h2>${escape(s.heading)}</h2>\n${blocks}`;
    })
    .join('\n');
  return page(
    doc.title,
    `<h1>${escape(doc.title)}</h1>
<p>${text(doc.intro)}</p>
${sections}
<p class="date">Last updated: ${escape(details.effectiveDate)}</p>`,
  );
}

const home = page(
  'Home',
  `<h1>Your cozy shelf of books, movies and series.</h1>
<p>Everything you want to read and watch, in one place. No more lists in your notes app.</p>
<h2>Why Cultivate.?</h2>
<p>It started with a messy notes app: one list of books a friend recommended, another of films to watch someday, a third of series everyone was talking about. They got long, scattered and forgotten.</p>
<p>Cultivate. puts them all on one cozy shelf. Add something in seconds, and it finds the cover for you. Keep track of what you <strong>want to</strong> read and watch, what's <strong>in progress</strong> and what's <strong>done</strong>, with private notes on each one.</p>
<p>Coming soon to the App Store.</p>
<p>Contact: ${text('{email}')}</p>`,
);

// Where Supabase sends people after they tap the link in the sign-up email.
// Supabase adds sign-in details (or an error) after "#" in the address: the page
// only reads whether there's an error, then removes the rest from the address bar.
const confirmed = page(
  'Email confirmed',
  `<div id="ok">
<h1>Your email is confirmed ☕</h1>
<p>Welcome to Cultivate.! Go back to the app and sign in with your email and password.</p>
<p>You can close this page.</p>
</div>
<div id="failed" hidden>
<h1>This link has expired</h1>
<p>Confirmation links only work once and for a limited time. Open Cultivate. and sign in with your email and password: if your email still needs confirming, the app will tell you, and you can create the account again to get a fresh link.</p>
<p>Need help? Write to ${text('{email}')}.</p>
</div>
<script>
  (function () {
    var hash = window.location.hash || '';
    var search = window.location.search || '';
    if (/error/.test(hash) || /error/.test(search)) {
      document.getElementById('ok').hidden = true;
      document.getElementById('failed').hidden = false;
    }
    // Remove the sign-in details from the address bar; this page doesn't use them.
    if (hash || search) history.replaceState(null, '', window.location.pathname);
  })();
</script>`,
);

mkdirSync(outDir, { recursive: true });
writeFileSync(join(outDir, 'index.html'), home);
writeFileSync(join(outDir, 'confirmed.html'), confirmed);
writeFileSync(join(outDir, 'privacy.html'), documentPage(legal.privacy));
writeFileSync(join(outDir, 'terms.html'), documentPage(legal.terms));
// Tell GitHub Pages to serve the files as they are.
writeFileSync(join(outDir, '.nojekyll'), '');
// Serve the pages on our own domain (DNS for it points at GitHub Pages).
writeFileSync(join(outDir, 'CNAME'), `${SITE_DOMAIN}\n`);
console.log('Wrote docs/index.html, confirmed.html, privacy.html and terms.html');
