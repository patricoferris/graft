---
title: Usage
date: 2025-07-14
---

To use [Graft]() you will need to install it via opam.

```
opam install graft
```

and after setting up a minimal [Forester
project](https://www.forester-notes.org/0052/index.xml), you can generate your
forest using:

```
graft forest --output=trees src
```

This assumes your `forest.toml` is set up to build from `trees` and all of your
markdown and bibtex files are stored in `src`.

## Development {#usage-dev}

Graft has most likely had plenty of improvements and bug fixes since the last
release. To grab a hold of those changes you can pin the package:

```
opam pin git+https://github.com/patricoferris/graft
```
