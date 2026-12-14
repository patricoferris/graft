module G = Grace
module D = G.Diagnostic

let print_error =
  Grace_ansi_renderer.pp_diagnostic ~code_to_string:Fun.id Fmt.stderr

let error fmt = D.create Error (D.Message.create fmt) |> print_error
let warning fmt = D.create Warning (D.Message.create fmt) |> print_error
