---
title: Asset links and Images
author: Patrick Ferris
date: 2026-12-14
---

```forester
\import{imports}
\since{0.2}
```

In [Forester], assets are content-addressed. To make this easier, [Forester]
provides a `route-asset` primitive that will replace the relative path to the
asset with its content-address.

In [Graft](index), we ask users to use a URI to request this behaviour. For example,
in [Forester] you may request a particular asset like so:

```
\xmlns:html{http://www.w3.org/1999/xhtml}
\<html:img>[src]{\route-asset{assets/images/my-great-illustration.jpg}}{}
```

Using markdown's built-in image syntax support, this, in [Graft], is equivalent to:

```
![My asset](route-asset:asset/images/img.png)
```

All that is needed is to use a `route-asset` URI scheme alongside a relative
path. You will, of course, have to register the correct asset directory in your
`forester.toml` configuration.

This works for all link types and not just images.
