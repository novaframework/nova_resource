-module(nova_resource_notifier).
-moduledoc ~"""
Dispatches the notifiers declared in a resource definition after a write.

An `#nr_notifier{}` with `type = pubsub` sends `{nova_resource, Action,
Record}` to every member of the `pg` group named by `target` in the default
scope. One with `type = callback` calls `target(Action, Record, Context)`,
which must be a fun of arity 3; other targets are ignored.
""".

-include("nova_resource.hrl").

-export([
    notify/4
]).

-doc ~"""
Runs every notifier whose `action` is `ActionName` or `'_'`, each in its own
spawned process, and returns `ok` without waiting. Failures in a notifier do
not reach the caller.
""".
-spec notify(module(), atom(), term(), #nr_context{}) -> ok.
notify(Resource, ActionName, Record, Ctx) ->
    Notifiers = matching_notifiers(Resource, ActionName),
    lists:foreach(
        fun(Notifier) ->
            spawn(fun() -> dispatch(Notifier, ActionName, Record, Ctx) end)
        end,
        Notifiers
    ),
    ok.

matching_notifiers(Resource, ActionName) ->
    [
        N
     || #nr_notifier{action = A} = N <- nova_resource:notifiers(Resource),
        A =:= ActionName orelse A =:= '_'
    ].

dispatch(#nr_notifier{type = pubsub, target = Channel}, ActionName, Record, _Ctx) ->
    Msg = {nova_resource, ActionName, Record},
    [Pid ! Msg || Pid <- pg:get_members(Channel)],
    ok;
dispatch(#nr_notifier{type = callback, target = Fun}, ActionName, Record, Ctx) when
    is_function(Fun, 3)
->
    Fun(ActionName, Record, Ctx);
dispatch(_Notifier, _ActionName, _Record, _Ctx) ->
    ok.
