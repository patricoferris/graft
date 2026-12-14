---
title: Subheadings are subtrees
date: 2025-07-15
---

```forester
\import{imports}
```

Markdown headings are automatically transformed into "anonymous subtrees"

## Anonymous!

Just like that. It means they allow authors to provide structure without
adhering to the atomicity principles.

## Interaction with Forester Subtrees

Markdown sections delimited by headings have no "closing tag". This means you
that you don't quite get the nice feature of [Forester] where subtrees can
be a standalone thing inside another text. Furthermore, including a subtree
will place it below the current hierarchy (as it pertains to the table of contents).

## Named subtrees {#named-subtrees}

```forester
\since{0.2}
```

Sometimes you don't want to create a new file just to have a referenceable
tree. In this case, you want a named subtree. In the markdown syntax you can
use [markdown heading
IDs](https://www.markdownguide.org/extended-syntax/#heading-ids) to name your
subtrees. For example this section has the following heading:

```
## Named subtrees {#named-subtrees}
```
