open Forester_core
open Astring

let forester = Cmarkit.Meta.key ()

let make_forester_link lbl =
  let meta = Cmarkit.Label.meta lbl in
  let meta = Cmarkit.Meta.tag forester meta in
  Cmarkit.Label.with_meta meta lbl

let with_forester_links = function
  | `Def _ as ctx -> Cmarkit.Label.default_resolver ctx
  | `Ref (_, _, (Some _ as def)) -> def (* As per doc definition *)
  | `Ref (_, ref, None) -> Some (make_forester_link ref)

let parse_markdown s =
  let doc =
    Cmarkit.Doc.of_string ~resolver:with_forester_links ~strict:false s
  in
  doc

let parse_jekyll_format s =
  match String.cut ~sep:"---\n" s with
  | None -> Ok (None, parse_markdown s)
  | Some (fields, body) ->
      (* Start of the file, we might have YAML *)
      if String.is_empty fields then
        match String.cut ~sep:"---\n" body with
        | None -> Ok (None, parse_markdown s)
        | Some (fields, body) ->
            let fields_yml = Yaml.of_string fields in
            let body = parse_markdown body in
            Result.map (fun f -> (Some f, body)) fields_yml
      else Ok (None, parse_markdown body)

let inline_to_string v =
  Cmarkit.Inline.to_plain_text ~break_on_soft:true v
  |> List.concat |> String.concat

let null_reader =
  Grace.Source.Reader.
    { id = 0; name = None; unsafe_get = (fun _ -> ' '); length = max_int }

let range_of_meta meta =
  let textloc = Cmarkit.Meta.textloc meta in
  let source = Cmarkit.Textloc.file textloc in
  let source = if source = "-" then `Reader null_reader else `File source in
  let s_pos = Cmarkit.Textloc.first_byte textloc in
  let s_pos = if s_pos < 0 then 0 else s_pos in
  let e_pos = Cmarkit.Textloc.last_byte textloc in
  let e_pos = if e_pos < 0 then 0 else e_pos in
  Range.create ~source
    (Grace.Byte_index.of_int s_pos)
    (Grace.Byte_index.of_int e_pos)

let make_ident ~ident_range ~group_range ~ident cs : Code.t =
  let ident = Code.Ident [ ident ] in
  let rident = Range.locate ident_range ident in
  let group = Code.Group (Braces, cs) in
  let rgroup = Range.locate group_range group in
  [ rident; rgroup ]

let parse_anon text =
  let lexbuf = Lexing.from_string text in
  let s_src = Grace.Source.{ name = None; content = text } in
  Forester_parser.Parse.parse (`String s_src) lexbuf

let needs_verb ?(parens = false) s =
  not
  @@ String.for_all
       (function
         | '{' | '}' | '[' | ']' | '%' -> false
         | ('(' | ')') when parens -> false
         | _ -> true)
       s

type html =
  | Text of string
  | Element of string * (string * string) list * html list

let parse_html s =
  let open Markup in
  string s |> parse_html |> signals
  |> tree
       ~text:(fun ss -> Text (String.concat ~sep:"" ss))
       ~element:(fun (_, name) attrs children ->
         Element
           (name, List.map (fun ((_, name), v) -> (name, v)) attrs, children))

let pp_html_attr fmt (name, value) = Fmt.pf fmt "[%s]{%s}" name value

let pp_attrs fmt = function
  | [] -> Fmt.nop fmt ()
  | attrs -> Fmt.(list ~sep:(Fmt.any "") pp_html_attr) fmt attrs

let convert_html_to_forester (html : html) =
  let buf = Buffer.create 128 in
  let rec loop : html -> unit = function
    | Element (name, attrs, rest) ->
        Buffer.add_string buf (Fmt.str "\\<html:%s>%a{" name pp_attrs attrs);
        List.iter loop rest;
        Buffer.add_string buf "}"
    | Text s ->
        if needs_verb ~parens:true s then begin
          Buffer.add_string buf "\\verb<<|";
          Buffer.add_string buf s;
          Buffer.add_string buf "<<"
        end
        else Buffer.add_string buf s
  in
  loop html;
  Buffer.contents buf

let link_dest_and_title ld =
  let dest =
    match Cmarkit.Link_definition.dest ld with
    | None -> `None
    | Some (link, _) when Cmarkit.Inline.Link.is_unsafe link -> `None
    | Some (link, _) -> (
        let uri = Uri.of_string link in
        match Uri.scheme uri with
        | Some "route-asset" -> `Route (Uri.path uri)
        | _ -> `Link link)
  in
  let title =
    match Cmarkit.Link_definition.title ld with
    | None -> ""
    | Some title ->
        String.concat ~sep:"\n" (List.map (fun (_, (t, _)) -> t) title)
  in
  (dest, title)

let make_link t lbl meta =
  let link, title = link_dest_and_title t in
  let r = range_of_meta meta in
  let txt' = Code.Group (Squares, lbl) |> Range.locate r in
  let link : Code.t =
    match link with
    | `None | `Link "" ->
        let lbl = Stdlib.String.lowercase_ascii title in
        [
          (if needs_verb lbl then Range.locate r (Code.Verbatim lbl)
           else Range.locate r (Code.Text lbl));
        ]
    | `Link link ->
        let buf = Buffer.create 8 in
        Cmarkit_html.buffer_add_pct_encoded_string buf link;
        let lbl = Buffer.contents buf |> String.trim in
        [
          (if needs_verb lbl then Range.locate r (Code.Verbatim lbl)
           else Range.locate r (Code.Text lbl));
        ]
    | `Route a ->
        let asset = Code.Text a in
        make_ident ~ident_range:r ~group_range:r ~ident:"route-asset"
          [ Range.locate r asset ]
  in
  let ref = Code.Group (Parens, link) |> Range.locate r in
  [ txt'; ref ]

let make_img ~link ~alt =
  let link =
    match link with
    | `None | `Link "" -> ""
    | `Link l -> l
    | `Route r -> Fmt.str "\\route-asset{%s}" r
  in
  let html =
    Element ("img", [ ("src", link); ("alt", alt) ], [])
    |> convert_html_to_forester
  in
  let html = "\\xmlns:html{http://www.w3.org/1999/xhtml}\n" ^ html in
  let codes =
    match parse_anon html with
    | Ok codes -> codes
    | Error diag ->
        Forester_parser.Parse.pp_error Fmt.stderr diag;
        failwith "Failed to parse forester HTML"
  in
  codes

let code_of_inline ?(end_space = false) defs folder acc
    (inline : Cmarkit.Inline.t) : Code.t Cmarkit.Folder.result =
  match inline with
  | Cmarkit.Inline.Text (s, meta) ->
      let range = range_of_meta meta in
      let s = if end_space then s ^ " " else s in
      let c = if needs_verb s then Code.Verbatim s else Text s in
      let code = Range.locate range c in
      Cmarkit.Folder.ret (acc @ [ code ])
  | Cmarkit.Inline.Code_span (span, meta) ->
      let txt = Cmarkit.Inline.Code_span.code span in
      let v = if needs_verb txt then Code.Verbatim txt else Code.Text txt in
      let r = range_of_meta meta in
      let c =
        make_ident ~ident_range:r ~group_range:r ~ident:"code"
          [ Range.locate r v ]
      in
      Cmarkit.Folder.ret (acc @ c)
  | Cmarkit.Inline.Autolink _ -> `Default
  | Cmarkit.Inline.Link (link, meta) -> (
      let txt = Cmarkit.Inline.Link.text link in
      match Cmarkit.Inline.Link.reference_definition defs link with
      | None ->
          (* Forester Links *)
          let lbl =
            String.concat ~sep:"\n"
              (Cmarkit.Inline.to_plain_text ~break_on_soft:false txt
              |> List.concat)
            |> String.trim
          in
          let r = range_of_meta meta in
          let txt' =
            Code.Group (Squares, [ Range.locate r @@ Code.Text lbl ])
            |> Range.locate r
          in
          let c =
            let lbl =
              String.map
                (function ' ' -> '-' | c -> c)
                (Stdlib.String.lowercase_ascii lbl)
            in
            if needs_verb lbl then Code.Verbatim lbl else Code.Text lbl
          in
          let link = Range.locate (range_of_meta meta) c in
          let ref = Code.Group (Parens, [ link ]) |> Range.locate r in
          Cmarkit.Folder.ret (acc @ [ txt'; ref ])
      | Some (Cmarkit.Link_definition.Def (t, meta)) ->
          let lbl = Cmarkit.Folder.fold_inline folder [] txt in
          let links = make_link t lbl meta in
          Cmarkit.Folder.ret (acc @ links)
      | _ -> `Default)
  | Cmarkit.Inline.Inlines _ -> Cmarkit.Folder.default
  | Cmarkit.Inline.Emphasis (emph, meta) ->
      let il = Cmarkit.Inline.Emphasis.inline emph in
      let c = Cmarkit.Folder.fold_inline folder [] il in
      let r = range_of_meta meta in
      let em = make_ident ~ident_range:r ~group_range:r ~ident:"em" c in
      Cmarkit.Folder.ret (acc @ em)
  | Cmarkit.Inline.Strong_emphasis (emph, meta) ->
      let il = Cmarkit.Inline.Emphasis.inline emph in
      let c = Cmarkit.Folder.fold_inline folder [] il in
      let r = range_of_meta meta in
      let em = make_ident ~ident_range:r ~group_range:r ~ident:"strong" c in
      Cmarkit.Folder.ret (acc @ em)
  | Cmarkit.Inline.Break (break, meta) -> (
      match Cmarkit.Inline.Break.type' break with
      | `Hard -> Cmarkit.Folder.default
      | `Soft ->
          let range = range_of_meta meta in
          let code = Range.locate range (Code.Text " ") in
          Cmarkit.Folder.ret (acc @ [ code ]))
  | Cmarkit.Inline.Ext_math_span (m, meta) ->
      let math = Cmarkit.Inline.Math_span.tex m in
      let r = range_of_meta meta in
      let math = Range.locate r (Code.Text math) in
      let code =
        if Cmarkit.Inline.Math_span.display m then Code.Math (Display, [ math ])
        else Code.Math (Inline, [ math ])
      in
      let range = range_of_meta meta in
      let code = Range.locate range code in
      Cmarkit.Folder.ret (acc @ [ code ])
  | Cmarkit.Inline.Image (link, _meta) -> (
      let txt = Cmarkit.Inline.Link.text link in
      match Cmarkit.Inline.Link.reference_definition defs link with
      | None -> Cmarkit.Folder.default
      | Some (Cmarkit.Link_definition.Def (t, _meta)) ->
          let link, _title = link_dest_and_title t in
          let alt =
            Cmarkit.Inline.to_plain_text ~break_on_soft:false txt
            |> List.map (String.concat ~sep:"")
            |> String.concat ~sep:"\n"
          in
          let img = make_img ~link ~alt in
          Cmarkit.Folder.ret (acc @ img)
      | _ -> `Default)
  | _ -> Cmarkit.Folder.default

let code_of_block ?(wrap = true) folder acc (block : Cmarkit.Block.t) :
    Code.t Cmarkit.Folder.result =
  match block with
  | Cmarkit.Block.Paragraph (para, meta) ->
      let range = range_of_meta meta in
      let inline = Cmarkit.Block.Paragraph.inline para in
      let codes = Cmarkit.Folder.fold_inline folder [] inline in
      let code =
        if wrap then
          make_ident ~ident_range:range ~group_range:range ~ident:"p" codes
        else codes
      in
      Cmarkit.Folder.ret (acc @ code)
  | Cmarkit.Block.Blocks _ -> Cmarkit.Folder.default
  | Cmarkit.Block.List (list, meta) ->
      let r = range_of_meta meta in
      let elements = Cmarkit.Block.List'.items list |> List.map fst in
      let blocks = List.map Cmarkit.Block.List_item.block elements in
      let codes = List.map (Cmarkit.Folder.fold_block folder []) blocks in
      let lis =
        List.concat_map
          (fun c -> make_ident ~ident_range:r ~group_range:r ~ident:"li" c)
          codes
      in
      let ul =
        make_ident ~ident_range:r ~group_range:r
          ~ident:
            (if
               Cmarkit.Block.List'.type' list |> function
               | `Unordered _ -> true
               | _ -> false
             then "ul"
             else "ol")
          lis
      in
      Cmarkit.Folder.ret (acc @ ul)
  | Cmarkit.Block.Code_block (cb, meta) -> (
      let lang = Cmarkit.Block.Code_block.info_string cb in
      match lang with
      | Some ("forester", _) -> (
          (* This allows us to escape into Forester syntax and do whatever. *)
          let lines =
            Cmarkit.Block.Code_block.code cb
            |> List.map fst |> String.concat ~sep:"\n"
          in
          let codes = parse_anon lines in
          match codes with
          | Ok c -> Cmarkit.Folder.ret (acc @ c)
          | Error diagnostic ->
              Fmt.epr "%a\n%!" Forester_parser.Parse.pp_error diagnostic;
              failwith "Failed to parse anonymous, forester code block")
      | _ ->
          let r = range_of_meta meta in
          let code = make_ident ~ident:"pre" in
          let lines =
            Cmarkit.Block.Code_block.code cb
            |> List.map fst |> String.concat ~sep:"\n"
            |> fun s -> Code.Verbatim s
          in
          let block =
            code ~ident_range:r ~group_range:r [ Range.locate r lines ]
          in
          Cmarkit.Folder.ret (acc @ block))
  | Cmarkit.Block.Block_quote (q, meta) ->
      let r = range_of_meta meta in
      let quote =
        make_ident ~group_range:r ~ident_range:r ~ident:"blockquote"
      in
      let content =
        Cmarkit.Block.Block_quote.block q |> Cmarkit.Folder.fold_block folder []
      in
      Cmarkit.Folder.ret (acc @ quote content)
  | Cmarkit.Block.Html_block (block, _meta) -> (
      let lines = block |> List.map fst |> String.concat ~sep:"\n" in
      match parse_html lines with
      | None ->
          Logs.warning (Fmt.str "Skipping HTML");
          Cmarkit.Folder.default
      | Some html ->
          let html = convert_html_to_forester html in
          let html = "\\xmlns:html{http://www.w3.org/1999/xhtml}\n" ^ html in
          let codes =
            match parse_anon html with
            | Ok codes -> codes
            | Error diag ->
                Forester_parser.Parse.pp_error Fmt.stderr diag;
                failwith "Failed to parse forester HTML"
          in
          Cmarkit.Folder.ret (acc @ codes))
  | Cmarkit.Block.Link_reference_definition _ -> Cmarkit.Folder.ret acc
  | _ -> Cmarkit.Folder.ret acc

(* We interpret headings as subtrees, so we first convert a document
   into a tree based on the headings. *)
type 'a tree = 'a node list

and 'a node = {
  heading : Cmarkit.Inline.t;
  id : string option;
  level : int;
  value : 'a;
  children : 'a node list;
}

let pp_tree pp_v ppf =
  let rec pp_subtree ppf = function
    | { children = s; heading; value; _ } ->
        let heading = inline_to_string heading in
        Format.fprintf ppf "{@[<hov 2>(%i)%s%a%a@]}" (List.length s) heading
          pp_v value
          Format.(pp_print_list pp_subtree)
          s
  in
  Format.pp_print_list pp_subtree ppf

let fold ~f ~acc v =
  let rec aux acc f = function
    | { children = []; value = v; _ } -> f acc v
    | { children = sections; _ } ->
        List.fold_left (fun a v -> aux a f v) acc sections
  in
  aux acc f v

let rec insert_node node = function
  | [] -> [ node ]
  | parent :: rest ->
      if node.level > parent.level then
        { parent with children = insert_node node parent.children } :: rest
      else node :: parent :: rest

let rec add_block_to_level ~level block = function
  | [] -> assert false
  | node :: rest ->
      if Int.equal node.level level then
        { node with value = node.value @ [ block ] } :: rest
      else
        { node with children = add_block_to_level ~level block node.children }
        :: rest

let extract_heading_id_from_string s =
  match String.cut ~sep:"{" s with
  | None -> None
  | Some (before, text) -> (
      match String.cut ~sep:"#" text with
      | None -> None
      | Some (_, id) -> (
          match String.cut ~sep:"}" id with
          | None -> None
          | Some (id, _) -> Some (before, String.trim id)))

let extract_heading_id il =
  let id = ref None in
  let inline _folder = function
    | Cmarkit.Inline.Text (txt, meta) -> (
        match extract_heading_id_from_string txt with
        | Some (before, heading_id) ->
            id := Some heading_id;
            Cmarkit.Mapper.ret @@ Cmarkit.Inline.Text (before, meta)
        | None -> Cmarkit.Mapper.default)
    | _ -> Cmarkit.Mapper.default
  in
  let mapper = Cmarkit.Mapper.make ~inline () in
  match Cmarkit.Mapper.map_inline mapper il with
  | None -> Fmt.failwith "Internal error: extracting heading IDs"
  | Some il -> (il, !id)

let doc_to_tree doc : Cmarkit.Block.t list * Cmarkit.Block.t list tree =
  let block _folder (current_level, toplevel, nodes) = function
    | Cmarkit.Block.Heading (h, _meta) ->
        let level = Cmarkit.Block.Heading.level h in
        let heading = Cmarkit.Block.Heading.inline h in
        let heading, id = extract_heading_id heading in
        let node = { heading; id; level; children = []; value = [] } in
        let nodes = insert_node node nodes in
        Cmarkit.Folder.ret (level, toplevel, nodes)
    | Cmarkit.Block.Blocks (_bs, _) ->
        (* As the docs say, "thread the fold" *)
        Cmarkit.Folder.default
    | block -> (
        match nodes with
        | [] -> Cmarkit.Folder.ret (current_level, toplevel @ [ block ], nodes)
        | _ :: _ ->
            let nodes = add_block_to_level ~level:current_level block nodes in
            Cmarkit.Folder.ret (current_level, toplevel, nodes))
  in
  let folder = Cmarkit.Folder.make ~block () in
  let _, top, nodes = Cmarkit.Folder.fold_doc folder (1, [], []) doc in
  (top, List.rev nodes)

let options = Hilite_markdown.Options.(set_ocaml_mdx_syntax true default)

let code_of_doc doc : Code.t =
  let defs = Cmarkit.Doc.defs doc in
  let syntax_highlighting =
    Hilite_markdown.transform ~options ~pre_class:"hilite" doc
  in
  let folder =
    Cmarkit.Folder.make ~block:code_of_block ~inline:(code_of_inline defs) ()
  in
  Cmarkit.Folder.fold_doc folder [] syntax_highlighting

let title defs il =
  let r = Cmarkit.Inline.meta il |> range_of_meta in
  Cmarkit.Folder.make ~block:code_of_block ~inline:(code_of_inline defs) ()
  |> fun f ->
  Cmarkit.Folder.fold_inline f [] il
  |> make_ident ~ident_range:r ~group_range:r ~ident:"title"

let rec tree_to_code :
    Config.t -> Cmarkit.Label.defs -> Cmarkit.Block.t list tree -> Code.t =
 fun config defs -> function
  | { children; value = blocks; heading; id; _ } :: rest ->
      let children = List.rev children in
      let title = title defs heading in
      let r = Cmarkit.Inline.meta heading |> range_of_meta in
      let id = Option.map (Range.locate r) id in
      let c =
        Cmarkit.Doc.make ~defs
          (Cmarkit.Block.Blocks (blocks, Cmarkit.Meta.none))
      in
      let current = code_of_doc c in
      let codes = tree_to_code config defs children in
      (Range.locate r @@ Code.Subtree (id, title @ current @ codes))
      :: tree_to_code config defs rest
  | [] -> []

let code_of_yaml ~range = function
  | None -> []
  | Some (`O assoc) ->
      let make_group s =
        Code.Group (Braces, [ Range.locate range (Code.Text s) ])
      in
      let rec extract_meta acc = function
        | [] -> (None, List.rev acc)
        | ("meta", `O v) :: rest -> (Some v, List.rev acc @ rest)
        | x :: rest -> extract_meta (x :: acc) rest
      in
      let meta, assoc = extract_meta [] assoc in
      let codes =
        List.fold_left
          (fun acc (k, v) ->
            let id = Code.Ident [ k ] in
            match v with
            | `String s ->
                if String.equal "date" k then
                  match
                    String.cuts ~sep:"-" s
                    |> List.filter (fun s -> not (String.equal "" s))
                    |> List.map String.trim
                  with
                  | [ year; month; day ] -> (
                      match
                        Ptime.of_date
                          ( int_of_string year,
                            int_of_string month,
                            int_of_string day )
                      with
                      | None -> invalid_arg s
                      | Some v ->
                          id :: (make_group @@ Ptime.to_rfc3339 v) :: acc)
                  | _ -> id :: make_group s :: acc
                else if String.equal "author" k then
                  Code.Ident [ "author"; "literal" ] :: make_group s :: acc
                else id :: make_group s :: acc
            | `Float f -> id :: (make_group @@ string_of_float f) :: acc
            | `Bool b -> id :: (make_group @@ string_of_bool b) :: acc
            | _ -> acc)
          [] (List.rev assoc)
      in
      let meta_codes =
        match meta with
        | None -> []
        | Some assoc ->
            let cs =
              List.fold_left
                (fun acc -> function
                  | k, `String s ->
                      Code.Ident [ "meta" ] :: make_group k :: make_group s
                      :: acc
                  | k, `Bool b ->
                      Code.Ident [ "meta" ] :: make_group k
                      :: make_group (string_of_bool b)
                      :: acc
                  | _ -> acc)
                [] assoc
            in
            cs
      in
      codes @ meta_codes
  | _ -> []

let parse_doc ~config doc =
  let defs = Cmarkit.Doc.defs doc in
  let toplevel, tree = doc_to_tree doc in
  let toplevel_codes =
    Cmarkit.Doc.make ~defs (Cmarkit.Block.Blocks (toplevel, Cmarkit.Meta.none))
    |> code_of_doc
  in
  let codes = tree_to_code config defs tree in
  toplevel_codes @ codes

let parse_doc ~config s =
  match parse_jekyll_format s with
  | Error (`Msg m) ->
      Fmt.string Fmt.stderr m;
      failwith "parse_doc"
  | Ok (yml, doc) ->
      (* Rough estimate of the Yaml range. *)
      let s_pos = Grace.Byte_index.initial in
      let e_pos =
        match yml with
        | None -> Grace.Byte_index.initial
        | Some yml ->
            Grace.Byte_index.of_int (String.length (Yaml.to_string_exn yml))
      in
      let s = Grace.Source.{ name = None; content = s } in
      let r = Range.create ~source:(`String s) s_pos e_pos in
      let yml_codes = List.map (Range.locate r) @@ code_of_yaml ~range:r yml in
      let body_codes = parse_doc ~config doc in
      yml_codes @ body_codes
