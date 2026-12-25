-module(test_note).

-behaviour(kura_schema).
-behaviour(nova_resource).

-include_lib("kura/include/kura.hrl").
-include_lib("nova_resource/include/nova_resource.hrl").

-export([table/0, fields/0, resource/0]).

table() -> ~"notes".

fields() ->
    [
        #kura_field{name = id, type = id, primary_key = true},
        #kura_field{name = title, type = string},
        #kura_field{name = body, type = text}
    ].

resource() ->
    #{
        repo => fake_repo,
        actions => [
            #nr_action{name = read, type = read},
            #nr_action{name = update, type = update, accept = [title]},
            #nr_action{name = destroy, type = destroy}
        ]
    }.
