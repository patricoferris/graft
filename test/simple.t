A simple markdown file with some frontmatter.
  $ cat >foo.md <<EOF
  > ---
  > title: Hello
  > date: 2025-07-16
  > author: Patrick Ferris
  > ---
  > 
  > Hello there !
  > EOF

Preprocessing a single tree

  $ graft tree foo.md
  
  \title{Hello}
  \date{2025-07-16T00:00:00-00:00}
  \author/literal{Patrick Ferris}
  \p{Hello there !}

Metadata in the file is also stored in the frontmatter.
  $ cat >foo.md <<EOF
  > ---
  > title: Hello
  > date: 2025-07-16
  > meta:
  >   external: https://example.org
  > ---
  > 
  > Hello there !
  > EOF

And converted correctly.
  $ graft tree foo.md
  
  \title{Hello}
  \date{2025-07-16T00:00:00-00:00}
  \meta{external}{https://example.org}
  \p{Hello there !}

HTML is possible.

  $ cat >html.md <<EOF
  > <p>hello</p>
  > EOF

And converted to XML-forester syntax.

  $ graft tree html.md
  \xmlns:html{http://www.w3.org/1999/xhtml}\<html:p>{hello}

OCaml code is possible.

  $ cat >ocaml.md << EOF
  > ~~~ocaml
  > let x = 42
  > ~~~
  > EOF

And we convert it to syntax highlighted HTML.

  $ graft tree ocaml.md
  \xmlns:html{http://www.w3.org/1999/xhtml}\<html:pre>[class]{hilite}{\<html:code>{\<html:span>[class]{ocaml-keyword}{let}\<html:span>[class]{ocaml-source}{ }\<html:span>[class]{ocaml-entity-name-function-binding}{x}\<html:span>[class]{ocaml-source}{ }\<html:span>[class]{ocaml-keyword-operator}{=}\<html:span>[class]{ocaml-source}{ }\<html:span>[class]{ocaml-constant-numeric-decimal-integer}{42}\<html:span>[class]{ocaml-source}{
  }}}

We have had trouble with links in the past, this checks that.

  $ cat >link.md <<EOF
  > [a link](https://example.org/#hash)
  > EOF

We ensure the hash is preserved!

  $ graft tree link.md
  
  \p{[a link](https://example.org/#hash)}

Next, we see if a syndication of a query roundtrips ok.

  $ cat >syn.md <<EOF
  > ~~~forester
  >  \syndicate-query-as-json-blob{shelter-logs}{
  >   \datalog{
  >    ?X -: {\rel/has-tag ?Z '{shelter-logs}}
  >   }
  >  }
  > ~~~
  > EOF

How does it look.

  $ graft tree syn.md
  
  \syndicate-query-as-json-blob{shelter-logs}{
    \datalog{ ?X -: {\rel/has-tag ?Z '{shelter-logs}} }
   }

We have had problems with combined inline stuff and paragraph soft breaks.

  $ cat > soft.md <<EOF
  > This is an _inline with some
  > emphasis_, but now that is done.
  > EOF

  $ graft tree soft.md
  
  \p{This is an \em{inline with some emphasis}, but now that is done.}

Inline links with reference links.

  $ cat > links.md <<EOF
  > Here is some text and a [link] goes in.
  > Other links default to [forester-links].
  > 
  > [link]: https://example.org
  > EOF

  $ graft tree links.md
  
  \p{Here is some text and a [link](https://example.org) goes in. Other links default to [forester-links](forester-links).}

Testing some simple bibtex.

  $ cat > refs.bib <<EOF
  > @article{mokhov-build-systems,
  > author = {Mokhov, Andrey and Mitchell, Neil and Jones, Simon},
  > title = {Build systems a la carte},
  > year = {2018},
  > issue_date = {September 2018},
  > publisher = {Association for Computing Machinery},
  > address = {New York, NY, USA},
  > volume = {2},
  > url = {https://doi.org/10.1145/3236774},
  > doi = {10.1145/3236774},
  > abstract = {Build systems are awesome, terrifying -- and unloved...},
  > journal={Proceedings of the ACM on Programming Languages},
  > articleno = {79},
  > numpages = {29},
  > keywords = {functional programming, build systems, algorithms}
  > }
  > EOF

  $ graft tree refs.bib
  
  \title{Build systems a la carte}
  \date{2018}
  \taxon{Reference}
  \tag{article}
  \author/literal{Andrey Mokhov}
  \author/literal{Neil Mitchell}
  \author/literal{Simon Jones}
  \meta{external}{https://doi.org/10.1145/3236774}
  \meta{journal}{Proceedings of the ACM on Programming Languages}
  \meta{doi}{10.1145/3236774}
  \subtree{
    
    \title{Abstract}
    \p{Build systems are awesome, terrifying -- and unloved...}
  }

Bib entries without a title will not be parsed and converted into trees.

  $ cat > err.bib <<EOF
  > @article{no_title,
  >   year=2026,
  >   author={Bactrian, Bob}
  > }
  > EOF

  $ graft tree err.bib 
  warning: Warning: Skipping Bibtex Entry no_title 2026

Images are converted to HTML directly.

  $ cat > index.md <<EOF
  > ![My image](assets/images.png)
  > EOF

  $ graft tree index.md
  
  \p{\xmlns:html{http://www.w3.org/1999/xhtml}\<html:img>[src]{assets/images.png}[alt]{My image}{}}

Users can request an asset to be routed using the `route-asset` URI scheme.

  $ cat > index.md <<EOF
  > [A normal link](https://example.org)
  > 
  > [A tree link]
  > 
  > [My paper](route-asset:assets/paper.pdf)
  > 
  > Which also works in images of course.
  > ![My image](route-asset:assets/img.png)
  > EOF

  $ graft tree index.md
  
  \p{[A normal link](https://example.org)}
  \p{[A tree link](a-tree-link)}
  \p{[My paper](\route-asset{assets/paper.pdf})}
  \p{Which also works in images of course. \xmlns:html{http://www.w3.org/1999/xhtml}\<html:img>[src]{\route-asset{assets/img.png}}[alt]{My image}{}}
