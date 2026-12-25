-module(test_owned).

-behaviour(kura_schema).
-behaviour(nova_resource).

-include_lib("kura/include/kura.hrl").
-include_lib("nova_resource/include/nova_resource.hrl").

-export([table/0, fields/0, resource/0]).

table() -> ~"owned_notes".

fields() ->
    [
        #kura_field{name = id, type = id, primary_key = true},
        #kura_field{name = user_id, type = integer},
        #kura_field{name = title, type = string}
    ].

resource() ->
    #{
        repo => fake_repo,
        actions => [#nr_action{name = read, type = read}],
        policies => [#nr_policy{action = '_', condition = fun owner/2}]
    }.

owner(#{id := UserId}, #{type := read}) ->
    fun(Query) -> kura_query:where(Query, {user_id, UserId}) end;
owner(Actor, Extra) ->
    maps:get(user_id, maps:get(record, Extra, #{}), undefined) =:= maps:get(id, Actor).
