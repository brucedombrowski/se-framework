# Transition

## Purpose

Deliver a versioned release to the people who will receive it, with the record of what is in it and what changed. Transition follows [Verification](verification.md) and [Configuration Management](../cross-cutting/configuration-management.md): a tag is the release, and git is the audit trail the release is cut from.

## Inputs

- A verified baseline on `main`
- A CHANGELOG.md with an [Unreleased] section (see [Configuration Management](../cross-cutting/configuration-management.md#changelog))
- Where the release is headed: the versions each recipient already has installed

## Release Process

1. Move [Unreleased] items to new version heading
2. Update comparison links
3. Commit: "Release vX.Y.Z"
4. Tag: `git tag -a vX.Y.Z -m "description"`
5. Push: `git push origin main --tags`

## Software Version Description

MIL-STD-498 5.12.2 and 5.13.3 ask for a Software Version Description (SVD, DI-IPSC-81442) for each site the software is delivered to: every user site, and the support site. It is generated, not written, so it cannot go stale:

- [`templates/software-version-description.md`](../../templates/software-version-description.md): the pattern, with section 3.3 ("Changes installed") baselined on what the recipient has installed rather than on our last tag
- [`scripts/svd.sh`](../../scripts/svd.sh): generates the document from the repository at one commit; tested by [`scripts/svd-test.sh`](../../scripts/svd-test.sh)
- [`templates/svd-release-workflow.md`](../../templates/svd-release-workflow.md): the release workflow that generates the SVD and attaches it to the release, so it is part of the release event
- [`templates/deployments.example.toml`](../../templates/deployments.example.toml): the site-to-installed-version record that `svd.sh --site` reads

## Standards

| Control | Standard | How Addressed |
|---------|----------|--------------|
| CM-3 | NIST SP 800-53 | The change record for a release is produced by the act of releasing: tag, then SVD |

## Agent Role

**Project Setup Agent** maintains the release infrastructure.
