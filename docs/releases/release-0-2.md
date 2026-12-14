---
title: v0.2.0
author: Patrick Ferris
date: 2026-12-15
meta:
  location: Belfast
---

## Breaking

Links have been vastly improved since the first release of [graft]. Previously,
all links to other trees needed to have an empty destination `[like so]()`. Now,
no destination is required at all, `[like so]`.

## Bug Fixes

- `#` is now converted to `%23` encoding which Forester struggled with.
- Some markdown code was being reversed when converted to Forester.

## Features

- Compatibility with Forester 6.0, including using the upstream pretty-printer for
  code generation.
- Markdown references at the end of a file are now used for link destinations.
- [Assets can be routed ](https://graft.sirref.org/graft-0009) using Forester's
  route-asset functionality.
- [Markdown images](https://graft.sirref.org/graft-0009) are now converted directly
  to HTML.
- [Named subtrees](https://graft.sirref.org/named-subtrees) are now available
  to users via Markdown heading IDs.

