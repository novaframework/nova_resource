-module(test_guarded).

-behaviour(nova_resource).

-include_lib("nova_resource/include/nova_resource.hrl").

-export([resource/0]).

resource() ->
    #{
        repo => fake_repo,
        actions => [#nr_action{name = read, type = read}],
        policies => [untyped_policy()]
    }.

untyped_policy() ->
    Policy = #nr_policy{action = read, condition = fun(_Actor, _Extra) -> true end},
    setelement(#nr_policy.condition, Policy, fun(_Actor, _Extra) -> unknown end).
