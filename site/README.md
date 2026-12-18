# site/

Source for the Pages site: `include.txt` lists what is published, `scripts/build-site.sh` assembles it into `_site/`, `index.html` is the landing page. This README is not in the include list, so it is not published.

## Hosting status (checked 2026-11-21)

Hosted Pages is on hold until a runner can be allocated. Use the viewer locally meanwhile (see "Use it locally" in [`templates/requirements-viewer.md`](../templates/requirements-viewer.md)).

- **Actions-based deploy (`.github/workflows/pages.yml`):** blocked. no runner was allocated for Actions jobs on this account, so no job started.
- **Branch-based Pages:** not a way around it. GitHub's docs say "Your GitHub Pages site will always be deployed with a GitHub Actions workflow run", including when publishing from a branch ([publishing source](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site)). That run uses standard GitHub-hosted runners, which GitHub lists as free "For GitHub Pages" ([Actions billing](https://docs.github.com/en/billing/managing-billing-for-your-products/managing-billing-for-github-actions/about-billing-for-github-actions)), so it should not consume minutes. The docs do not say whether a free-listed run still starts when no runner is allocated; that is untested, and nothing was triggered to find out.
- **Private-repo Pages needs a paid plan:** the plans page lists Pages under private-repository features for Pro and Team only, and Free only for "GitHub Pages in public repositories" ([plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans)). The plan is unconfirmed. Pages is not enabled for this repository (the Pages API returns 404).
- **The site is public regardless:** the same page says publishing a Pages site privately requires an organization on GitHub Enterprise Cloud. A personal-account site is public even for a private repo.
