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
