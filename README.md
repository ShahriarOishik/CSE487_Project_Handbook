# CSE487 Project Handbook

An interactive guide to the CSE487 Track 2 PKI lab for two Linux Mint Xfce VMs. Follow the core build, pick extensions, track tests, and download the starter kit from the site.

## Open locally

Open [`website/index.html`](website/index.html) in a browser. The HTML is self-contained and works offline.

## Deploy on Vercel

1. In Vercel, choose **Add New → Project**, then import `ShahriarOishik/CSE487_Project_Handbook` from GitHub.
2. Leave the **Root Directory** at the repository root and select **Other** if Vercel asks for a framework preset.
3. Click **Deploy**. The included [`vercel.json`](vercel.json) publishes the checked-in `website/index.html` at `/`, with no install command, build command, or environment variables.

If you entered the old `mkdir -p dist && cp website/index.html dist/index.html` command in the dashboard, clear the build override, remove the `dist` output override, and make sure **Root Directory** is the repository root. Deploy the latest `main` commit so Vercel uses the updated configuration.

## Maintain the handbook

Edit the [Mint runbook](track2-work-plan/mint-runbook/README.md) or website source, then rebuild using the [website README](website/README.md). Commit the updated `website/index.html` alongside the source changes; Vercel deploys the checked-in HTML.
