-module(nova_resource_api_tests).

-include_lib("eunit/include/eunit.hrl").

id_test_() ->
    [
        ?_assertEqual({ok, 42}, id(#{bindings => #{~"id" => ~"42"}})),
        ?_assertEqual(error, id(#{bindings => #{~"id" => ~"abc"}})),
        ?_assertEqual(none, id(#{bindings => #{id => ~"42"}})),
        ?_assertEqual(none, id(#{bindings => #{}})),
        ?_assertEqual(none, id(#{}))
    ].

id(Req) ->
    nova_resource_api:id(test_post, Req).

routes_test() ->
    #{prefix := ~"/posts", routes := Routes} = nova_resource_api:routes(test_post, #{}),
    Paths = lists:sort([{Path, Methods} || {Path, _, #{methods := Methods}} <- Routes]),
    ?assertEqual(
        [
            {~"", [get]},
            {~"", [post]},
            {~"/:id", [delete]},
            {~"/:id", [get]},
            {~"/:id", [put]},
            {~"/:id", [put]}
        ],
        Paths
    ).
