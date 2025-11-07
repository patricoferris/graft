open Forester_core
open Bytesrw

type common = {
  kind : string;
  title : string;
  authors : Bib.Name.t list;
  year : int;
  doi : string;
  abstract : string option;
  journal : string option;
  url : string option;
}

let to_common ((k, e) : string * Bib.entry) =
  match
    ( Bib.type' e,
      Bib.title e,
      Bib.author e,
      Bib.year e,
      Bib.doi e,
      Bib.abstract e,
      Bib.journal e,
      Bib.url e )
  with
  | kind, Some title, authors, Some year, doi, abstract, journal, url ->
      let doi = Option.value ~default:"" doi in
      Some (k, { kind; title; authors; year; doi; abstract; journal; url })
  | _ ->
      Fmt.epr "Warning: Skipping Bibtex Entry %s\n%!" k;
      None

let rec inline_string ?(emph = false) s =
  if emph then
    Cmarkit.Inline.Strong_emphasis
      ( Cmarkit.Inline.Emphasis.make (inline_string ~emph:false s),
        Cmarkit.Meta.none )
  else Cmarkit.Inline.Text (s, Cmarkit.Meta.none)

let string_value name = function None -> [] | Some v -> [ (name, `String v) ]

let parse_doc ?filename ~config s =
  let data = Bib.decode ?filename (Bytes.Reader.of_string s) |> Bib.of_raw in
  let entries = List.filter_map to_common data in
  let entry_to_document (key, c) =
    let authors =
      List.map (fun s -> ("author", `String (Bib.Name.display s))) c.authors
    in
    let nodes =
      `O
        ([
           ("title", `String c.title);
           ("date", `String (string_of_int c.year));
           ("taxon", `String "Reference");
           ("tag", `String c.kind);
           ( "meta",
             `O
               ([ ("doi", Yaml.Util.string c.doi) ]
               @ string_value "journal" c.journal
               @ string_value "external" c.url) );
         ]
        @ authors)
    in
    let lines = Option.map inline_string c.abstract in
    let md =
      Cmarkit.Doc.make
        (Cmarkit.Block.Blocks
           ( ([
                Cmarkit.Block.Heading
                  ( Cmarkit.Block.Heading.make ~level:2
                      (inline_string "Abstract"),
                    Cmarkit.Meta.none );
              ]
             @
             match lines with
             | None -> []
             | Some lines ->
                 [
                   Cmarkit.Block.Paragraph
                     (Cmarkit.Block.Paragraph.make lines, Cmarkit.Meta.none);
                 ]),
             Cmarkit.Meta.none ))
    in
    let meta_nodes =
      List.map (Range.locate_opt None) @@ Markdown.code_of_yaml (Some nodes)
    in
    let body_nodes =
      Markdown.parse_doc ~config (Cmarkit_commonmark.of_doc md)
    in
    (key, meta_nodes @ body_nodes)
  in
  List.map entry_to_document entries
