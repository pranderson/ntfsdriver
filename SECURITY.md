# Security Policy

NTFS Driver installs a privileged helper that runs as root through `sudo`.
Security reports are taken seriously.

## Reporting a vulnerability

Please **do not open a public issue**. Use GitHub's private
[security advisory form](https://github.com/pranderson/ntfsdriver/security/advisories/new)
with a description, the affected version and steps to reproduce.

## Scope

Of particular interest:

- any way to make `helper/ntfsdriver-helper` act on an internal disk, a whole
  disk, a non-NTFS partition, or a path chosen by the caller;
- any way to execute arbitrary code as root through the helper, the engine in
  `/opt/ntfsdriver` or the sudo rule;
- data-loss bugs in the mount/unmount/eject flow.

The security model is described in [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md#security-model).

## No warranty

As stated in the [LICENSE](LICENSE), this software is provided "as is",
without warranty of any kind.
