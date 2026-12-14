(lang dune 3.19)
(cram enable)

(name graft)

(generate_opam_files true)

(source
 (uri https://git.sirref.org/graft))

(bug_reports https://github.com/graft/issues)
(homepage https://graft.sirref.org)

(authors "Patrick Ferris <patrick@sirref.org>")

(maintainers "Patrick Ferris <patrick@sirref.org>")

(license MIT)

(package
 (name graft)
 (synopsis "A Forester Preprocessor")
 (description "Graft is a tool for writing forester forests using markdown and bibtex")
 (depends
   ocaml
   (forester (>= "6.0"))
   cmarkit
   yaml
   bibfmt 
   (hilite (>= "0.6.0"))
   markup
   astring
   eio_main
  )
 (tags
  (forester)))

; See the complete stanza docs at https://dune.readthedocs.io/en/stable/reference/dune-project/index.html
