-module(nova_resource_state_machine).
-moduledoc ~"""
State machine support for nova_resource.

Declares valid states and transitions for a resource field. Validates
transitions in the changeset pipeline and runs transition hooks.

`before_transition` hooks are `{From, To, fun((Changeset) -> Changeset)}` and
run in the changeset pipeline when the transition is valid.
`after_transition` hooks are `{From, To, fun((Record) -> term())}` and run
with the saved record after an update action has saved it. `'_'` matches any
state. Matching hooks run in list order. Add `changeset_fun/1` to the action's
`changes` and `after_save_fun/1` to its `after_save`.

## Example

```erlang
%% order_resource.erl
-behaviour(nova_resource).
-include_lib("nova_resource/include/nova_resource.hrl").

resource() ->
    SM = nova_resource_state_machine:new(status, #{
        states => [pending, confirmed, shipped, delivered, cancelled],
        transitions => [
            {pending, confirmed},
            {confirmed, shipped},
            {shipped, delivered},
            {pending, cancelled},
            {confirmed, cancelled}
        ]
    }),
    #{
        repo => my_repo,
        actions => [
            #nr_action{
                name = transition,
                type = update,
                accept = [status],
                changes = [nova_resource_state_machine:changeset_fun(SM)],
                after_save = [nova_resource_state_machine:after_save_fun(SM)]
            }
        ]
    }.
```
""".

-include("nova_resource.hrl").
-include_lib("kura/include/kura.hrl").

-export([
    new/2,
    changeset_fun/1,
    after_save_fun/1,
    valid_transition/3,
    valid_transitions_from/2,
    states/1
]).

-ignore_xref([valid_transition/3, valid_transitions_from/2, states/1]).

-export_type([state_machine/0]).

-doc "A state machine configuration created with `new/2`.".
-opaque state_machine() :: #{
    field := atom(),
    states := [atom()],
    transitions := [{atom(), atom()}],
    before_transition := [{atom(), atom(), fun()}],
    after_transition := [{atom(), atom(), fun()}]
}.

-doc "Create a new state machine configuration.".
-spec new(atom(), map()) -> state_machine().
new(Field, Opts) ->
    #{
        field => Field,
        states => maps:get(states, Opts, []),
        transitions => maps:get(transitions, Opts, []),
        before_transition => maps:get(before_transition, Opts, []),
        after_transition => maps:get(after_transition, Opts, [])
    }.

-doc "Return a changeset change function that validates state transitions.".
-spec changeset_fun(state_machine()) -> fun().
changeset_fun(SM) ->
    fun(CS, _Ctx) -> validate_transition(CS, SM) end.

-doc """
Return an `after_save` hook for update actions that runs the matching
`after_transition` hooks with the saved record when the field's value differs
between the stored and the saved record.
""".
-spec after_save_fun(state_machine()) -> fun((map(), map(), #nr_context{}) -> ok).
after_save_fun(#{field := Field, after_transition := Hooks}) ->
    fun(Before, After, _Ctx) ->
        From = maps:get(Field, Before, undefined),
        case maps:get(Field, After, undefined) of
            From -> ok;
            To -> run_after_hooks(Hooks, From, To, After)
        end
    end.

-doc "Check if a transition from `From` to `To` is valid.".
-spec valid_transition(state_machine(), atom(), atom()) -> boolean().
valid_transition(#{transitions := Transitions}, From, To) ->
    lists:member({From, To}, Transitions).

-doc "Return all valid target states from a given state.".
-spec valid_transitions_from(state_machine(), atom()) -> [atom()].
valid_transitions_from(#{transitions := Transitions}, From) ->
    [To || {F, To} <- Transitions, F =:= From].

-doc "Return all defined states.".
-spec states(state_machine()) -> [atom()].
states(#{states := States}) ->
    States.

%%----------------------------------------------------------------------
%% Internal
%%----------------------------------------------------------------------

validate_transition(CS, #{field := Field, transitions := Transitions} = SM) ->
    CurrentValue = maps:get(Field, CS#kura_changeset.data, undefined),
    case kura_changeset:get_change(CS, Field) of
        undefined ->
            CS;
        NewValue ->
            case lists:member({CurrentValue, NewValue}, Transitions) of
                true ->
                    run_before_hooks(CS, CurrentValue, NewValue, SM);
                false ->
                    Msg = iolist_to_binary(
                        io_lib:format(
                            "invalid transition from ~p to ~p", [CurrentValue, NewValue]
                        )
                    ),
                    kura_changeset:add_error(CS, Field, Msg)
            end
    end.

run_before_hooks(CS, From, To, #{before_transition := Hooks}) ->
    before_hooks(Hooks, From, To, CS).

before_hooks([], _From, _To, CS) ->
    CS;
before_hooks([{F, T, Fun} | Rest], From, To, CS) ->
    case matches(F, T, From, To) of
        true -> before_hooks(Rest, From, To, Fun(CS));
        false -> before_hooks(Rest, From, To, CS)
    end.

run_after_hooks([], _From, _To, _Record) ->
    ok;
run_after_hooks([{F, T, Fun} | Rest], From, To, Record) ->
    _ = matches(F, T, From, To) andalso Fun(Record),
    run_after_hooks(Rest, From, To, Record).

matches(F, T, From, To) ->
    (F =:= From orelse F =:= '_') andalso (T =:= To orelse T =:= '_').
