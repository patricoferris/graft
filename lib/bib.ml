open Forester_core
open Astring

module Name = struct
  type t = { first : string; last : string; suffix : string option }

  let v ?suffix ~first ~last () = { first; last; suffix }
  let first t = t.first
  let last t = t.last
  let suffix t = t.suffix

  let of_string s =
    match String.cuts ~sep:"," s with
    | [ fullname ] -> (
        match
          String.cuts ~sep:" " (String.trim fullname)
          |> List.filter (fun s -> not (String.equal s ""))
        with
        | [ first; last ] -> { first; last; suffix = None }
        | _ -> Fmt.invalid_arg "Expected <firstname> <lastname> but got: %s" s)
    | [ last; first ] ->
        { first = String.trim first; last = String.trim last; suffix = None }
    | [ last; suffix; first ] ->
        {
          first = String.trim first;
          last = String.trim last;
          suffix = Some (String.trim suffix);
        }
    | _ -> Fmt.invalid_arg "Too many commas in name: %s" s

  let display t =
    match t.suffix with
    | None -> t.first ^ " " ^ t.last
    | Some suffix -> t.first ^ " " ^ t.last ^ " " ^ suffix

  let to_bibtex t =
    match t.suffix with
    | None -> Fmt.str "%s, %s" t.last t.first
    | Some suffix -> Fmt.str "%s, %s, %s" t.last suffix t.first
end

type common = {
  kind : string;
  title : string;
  authors : Name.t list;
  year : int;
  doi : string;
  abstract : string option;
  journal : string option;
  url : string option;
}

module Field = struct
  let field_value_to_string = function
    | Bibtex.(QuotedStringValue s) -> s
    | Bibtex.(BracedStringValue s) -> s
    | Bibtex.(UnquotedStringValue s) -> s
    | Bibtex.(NumberValue n) -> string_of_int n

  let as_string f =
    List.find_map (function
      | Bibtex.Field { name; value } when String.equal name f ->
          Some (field_value_to_string value)
      | _ -> None)

  let as_int f =
    List.find_map (function
      | Bibtex.Field { name; value = NumberValue n } when String.equal name f ->
          Some n
      | Bibtex.Field { name; value } when String.equal name f -> (
          match field_value_to_string value |> int_of_string_opt with
          | Some n -> Some n
          | None -> None)
      | _ -> None)
end

let kind_to_string = function
  | Bibtex.Article -> "article"
  | Book -> "book"
  | Booklet -> "booklet"
  | Conference -> "conference"
  | InBook -> "inbook"
  | InCollection -> "incollection"
  | InProceedings -> "inproceedings"
  | Manual -> "manual"
  | MastersThesis -> "mastersthesis"
  | Misc -> "misc"
  | PhdThesis -> "phdthesis"
  | Proceedings -> "proceedings"
  | TechReport -> "techreport"
  | Unpublished -> "unpublished"

let names s =
  String.cuts ~sep:" and " s
  |> List.filter (fun s -> not (String.is_empty s))
  |> List.map String.trim |> List.map Name.of_string

let to_common (e : Bibtex.bibtex_entry) =
  match
    ( kind_to_string e.entry_type,
      Field.as_string "title" e.contents,
      Field.as_string "author" e.contents
      |> Option.map names |> Option.value ~default:[],
      Field.as_int "year" e.contents,
      Field.as_string "doi" e.contents,
      Field.as_string "abstract" e.contents,
      Field.as_string "journal" e.contents,
      Field.as_string "url" e.contents )
  with
  | kind, Some title, authors, Some year, doi, abstract, journal, url ->
      let doi = Option.value ~default:"" doi in
      Some
        (e.citekey, { kind; title; authors; year; doi; abstract; journal; url })
  | _ ->
      Logs.warning
        (Fmt.str "Warning: Skipping Bibtex Entry %s %a\n%!" e.citekey
           Fmt.(option int)
           (Field.as_int "year" e.contents));
      None

let rec inline_string ?(emph = false) s =
  if emph then
    Cmarkit.Inline.Strong_emphasis
      ( Cmarkit.Inline.Emphasis.make (inline_string ~emph:false s),
        Cmarkit.Meta.none )
  else Cmarkit.Inline.Text (s, Cmarkit.Meta.none)

let string_value name = function None -> [] | Some v -> [ (name, `String v) ]

let pp_error ppf ({ line; position; message } : Bibtex.parse_error) =
  Fmt.pf ppf "%i:%i %s" line position message

let parse_doc ?filename ~config s =
  let Bibtex.{ items = data; errors } = Bibtex.parse_bibtex_with_errors s in
  match errors with
  | _ :: _ ->
      Logs.error
        (Fmt.str "Bibtex parsing: %a"
           (Fmt.brackets @@ Fmt.list ~sep:Fmt.comma pp_error)
           errors);
      Error "parsing bibtex"
  | [] ->
      let entries =
        List.filter_map (function Bibtex.Entry e -> Some e | _ -> None) data
      in
      let source = Grace.Source.{ name = filename; content = s } in
      let range =
        Range.create ~source:(`String source) Grace.Byte_index.initial
          Grace.Byte_index.initial
      in
      let entries = List.filter_map to_common entries in
      let entry_to_document (key, c) =
        let authors =
          List.map (fun s -> ("author", `String (Name.display s))) c.authors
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
          List.map (Range.locate range)
          @@ Markdown.code_of_yaml ~range (Some nodes)
        in
        let body_nodes =
          Markdown.parse_doc ~config (Cmarkit_commonmark.of_doc md)
        in
        (key, meta_nodes @ body_nodes)
      in
      Ok (List.map entry_to_document entries)
