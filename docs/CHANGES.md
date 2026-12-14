---
title: Releases
author: Patrick Ferris
---

[Graft](index) release log written to be included into the documentation.

## v0.2.0 2026-12-15 Belfast

### Bug Fixes

- `#` is now converted to `%23` encoding which Forester struggled with.
- Some markdown code was being reversed when converted to Forester.

### Features

- Compatibility with Forester 6.0, including using the upstream pretty-printer for
  code generation.
- [Assets can be routed ](https://graft.sirref.org/graft-0009) using Forester's
  route-asset functionality.
- [Markdown images](https://graft.sirref.org/graft-0009) are now converted directly
  to HTML.
- [Named subtrees](https://graft.sirref.org/named-subtrees) are now available
  to users via Markdown heading IDs.

## v0.1.0 2025-07-17 Belfast

Initial release of [Graft](https://graft.sirref.org), a tool for compiling
markdown and bibtex to
[Forester](https://www.forester-notes.org/index/index.xml) trees.
