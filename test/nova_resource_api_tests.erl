-module(nova_resource_api_tests).

-include_lib("eunit/include/eunit.hrl").

routes_test() ->
    ?assertEqual(
        [
            {~"", [get]},
            {~"", [post]},
            {~"/:id", [delete]},
            {~"/:id", [get]},
            {~"/:id", [put]},
            {~"/:id/publish", [put]}
        ],
        paths(test_post)
    ).

secondary_update_test() ->
    ?assertEqual([{~"/:id", [put]}, {~"/:id/transition", [put]}], paths(test_task)).

unique_test_() ->
    [
        ?_assertEqual(lists:usort(paths(R)), paths(R))
     || R <- [test_post, test_task, test_note, test_owned]
    ].

paths(Resource) ->
    #{routes := Routes} = nova_resource_api:routes(Resource, #{}),
    lists:sort([{Path, Methods} || {Path, _, #{methods := Methods}} <- Routes]).

handler_test_() ->
    {setup, fun env/0, fun unenv/1, [
        fun read_by_id/0,
        fun read_bad_id/0,
        fun read_all/0,
        fun update/0,
        fun destroy/0,
        fun missing/0,
        fun fields/0,
        fun owner_read/0,
        fun secondary_dispatch/0
    ]}.

env() ->
    application:set_env(kura, repos, #{
        fake_repo => #{
            pool_module => kura_pool_ets,
            driver_module => fake_driver,
            dialect => kura_dialect_pg
        }
    }).

unenv(_) ->
    application:unset_env(kura, repos).

read_by_id() ->
    rows([note()]),
    ?assertEqual({json, #{~"data" => json_note()}}, handle(read, #{bindings => #{~"id" => ~"7"}})),
    ?assertMatch([{_, [7, 1]}], queries()).

read_bad_id() ->
    rows([note()]),
    ?assertMatch({json, 404, _, _}, handle(read, #{bindings => #{~"id" => ~"abc"}})),
    ?assertEqual([], queries()).

read_all() ->
    rows([note()]),
    ?assertEqual({json, #{~"data" => [json_note()]}}, handle(read, #{})).

update() ->
    rows([note()]),
    Req = #{bindings => #{~"id" => ~"7"}, json => #{~"title" => ~"new"}},
    ?assertEqual({json, #{~"data" => json_note()}}, handle(update, Req)),
    ?assertMatch([{<<"SELECT", _/binary>>, [7]}, {<<"UPDATE", _/binary>>, [~"new", 7]}], queries()).

destroy() ->
    rows([note()]),
    ?assertEqual({status, 204}, handle(destroy, #{bindings => #{~"id" => ~"7"}})),
    ?assertMatch([{<<"SELECT", _/binary>>, [7]}, {<<"DELETE", _/binary>>, [7]}], queries()).

missing() ->
    rows([]),
    ?assertMatch({json, 404, _, _}, handle(destroy, #{bindings => #{~"id" => ~"7"}})).

fields() ->
    rows([note()]),
    #{routes := Routes} = nova_resource_api:routes(test_note, #{fields => [title]}),
    [Handler] = [H || {~"/:id", H, #{methods := [get]}} <- Routes],
    ?assertEqual(
        {json, #{~"data" => #{~"title" => ~"t"}}}, Handler(#{bindings => #{~"id" => ~"7"}})
    ).

owner_read() ->
    rows([#{id => 1, user_id => 42, title => ~"mine"}]),
    Req = #{auth_data => #{id => 42}},
    ?assertMatch({json, #{~"data" := [_]}}, nova_resource_api:handle(test_owned, read, Req)),
    ?assertMatch([{<<"SELECT", _/binary>>, [42]}], queries()).

secondary_dispatch() ->
    rows([#{id => 1, title => ~"t", status => draft}]),
    nova_resource:invalidate_cache(test_task),
    #{routes := Routes} = nova_resource_api:routes(test_task, #{}),
    [Handler] = [H || {~"/:id/transition", H, _} <- Routes],
    Req = #{bindings => #{~"id" => ~"1"}, json => #{~"status" => ~"published"}},
    ?assertMatch({json, #{~"data" := _}}, Handler(Req)),
    ?assertMatch([_, {<<"UPDATE \"tasks\" SET \"status\"", _/binary>>, _}], queries()).

handle(Action, Req) ->
    nova_resource_api:handle(test_note, Action, Req).

rows(Rows) ->
    erase(fake_driver_queries),
    put(fake_driver_rows, Rows).

queries() ->
    case get(fake_driver_queries) of
        undefined -> [];
        Queries -> Queries
    end.

note() ->
    #{id => 7, title => ~"t", body => ~"b"}.

json_note() ->
    #{~"id" => 7, ~"title" => ~"t", ~"body" => ~"b"}.
