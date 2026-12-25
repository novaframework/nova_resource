-module(test_task).

-behaviour(kura_schema).
-behaviour(nova_resource).

-include_lib("kura/include/kura.hrl").
-include_lib("nova_resource/include/nova_resource.hrl").

-export([table/0, fields/0, resource/0]).

table() -> ~"tasks".

fields() ->
    [
        #kura_field{name = id, type = id, primary_key = true},
        #kura_field{name = title, type = string},
        #kura_field{name = status, type = {enum, [draft, published, archived]}}
    ].

resource() ->
    SM = nova_resource_state_machine:new(status, #{
        states => [draft, published, archived],
        transitions => [{draft, published}, {published, archived}],
        after_transition => [
            {draft, published, fun published/1},
            {'_', archived, fun archived/1},
            {'_', '_', fun transitioned/1}
        ]
    }),
    #{
        repo => fake_repo,
        actions => [
            #nr_action{
                name = edit,
                type = update,
                accept = [title],
                after_save = [fun crash/3, fun saved/3]
            },
            #nr_action{
                name = transition,
                type = update,
                accept = [status],
                changes = [nova_resource_state_machine:changeset_fun(SM)],
                after_save = [nova_resource_state_machine:after_save_fun(SM)]
            }
        ]
    }.

crash(_Before, _After, _Ctx) ->
    error(boom).

saved(Before, After, _Ctx) ->
    self() ! {saved, Before, After}.

published(Record) ->
    self() ! {published, Record}.

archived(Record) ->
    self() ! {archived, Record}.

transitioned(Record) ->
    self() ! {transitioned, Record}.
