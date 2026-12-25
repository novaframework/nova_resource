-module(nova_resource_action_tests).

-include_lib("eunit/include/eunit.hrl").
-include_lib("nova_resource/include/nova_resource.hrl").

after_save_test_() ->
    {setup, fun env/0, fun unenv/1, [
        fun saved/0,
        fun transition/0,
        fun wildcard/0,
        fun unchanged/0
    ]}.

env() ->
    nova_resource:invalidate_cache(test_task),
    application:set_env(kura, repos, #{
        fake_repo => #{
            pool_module => kura_pool_ets,
            driver_module => fake_driver,
            dialect => kura_dialect_pg
        }
    }).

unenv(_) ->
    application:unset_env(kura, repos).

saved() ->
    Before = task(draft),
    After = (task(draft))#{title => ~"new"},
    rows([After]),
    ?assertEqual({ok, After}, run(edit, Before, #{~"title" => ~"new"})),
    ?assertEqual({saved, Before, After}, next()).

transition() ->
    After = task(published),
    rows([After]),
    ?assertEqual({ok, After}, run(transition, task(draft), #{~"status" => ~"published"})),
    ?assertEqual([{published, After}, {transitioned, After}], drain()).

wildcard() ->
    After = task(archived),
    rows([After]),
    ?assertEqual({ok, After}, run(transition, task(published), #{~"status" => ~"archived"})),
    ?assertEqual([{archived, After}, {transitioned, After}], drain()).

unchanged() ->
    Before = task(draft),
    rows([Before]),
    ?assertEqual({ok, Before}, run(transition, Before, #{})),
    ?assertEqual([], drain()).

run(Action, Record, Params) ->
    nova_resource_action:run(
        test_task, Action, #{record => Record, params => Params}, #nr_context{repo = fake_repo}
    ).

task(Status) ->
    #{id => 1, title => ~"t", status => Status}.

rows(Rows) ->
    drain(),
    erase(fake_driver_queries),
    put(fake_driver_rows, Rows).

next() ->
    receive
        Msg -> Msg
    after 0 -> none
    end.

drain() ->
    receive
        Msg -> [Msg | drain()]
    after 0 -> []
    end.
