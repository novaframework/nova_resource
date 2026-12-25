-module(nova_resource_policy).
-moduledoc ~"""
Evaluates the policies declared in a resource definition.

An `#nr_policy{}` applies to the action named in `action`, or to every action
when it is `'_'`. Its `condition` is called as `Condition(Actor, Extra)`.
For writes it must return `true` to allow; any other value denies. For reads
`Extra` is `#{type => read}` and the condition may also return a fun that
takes and returns a kura query, which is used to narrow the query instead of
denying.

When no policy matches, access is allowed. When at least one matches and the
context has no actor (`undefined`), access is denied.
""".

-include("nova_resource.hrl").

-export([
    authorize/3,
    authorize/4,
    filter_query/3
]).

-doc "Same as `authorize/4` with `Extra = #{}`.".
-spec authorize(module(), atom(), #nr_context{}) -> ok | {error, forbidden}.
authorize(Resource, ActionName, #nr_context{actor = Actor} = _Ctx) ->
    Policies = matching_policies(Resource, ActionName),
    case Policies of
        [] ->
            ok;
        _ when Actor =:= undefined ->
            {error, forbidden};
        _ ->
            evaluate_mutation_policies(Policies, Actor, #{})
    end.

-doc ~"""
Checks whether the context's actor may run `ActionName` on `Resource`.
Every matching policy condition is called with the actor and `Extra` and must
return `true`. Returns `ok` or `{error, forbidden}`.
""".
-spec authorize(module(), atom(), map(), #nr_context{}) -> ok | {error, forbidden}.
authorize(Resource, ActionName, Extra, #nr_context{actor = Actor} = _Ctx) ->
    Policies = matching_policies(Resource, ActionName),
    case Policies of
        [] ->
            ok;
        _ when Actor =:= undefined ->
            {error, forbidden};
        _ ->
            evaluate_mutation_policies(Policies, Actor, Extra)
    end.

-doc ~"""
Applies the read policies for the context's action to `Query`.

Each matching condition is called with the actor and `#{type => read}`:
`true` keeps the query, a fun of arity 1 is applied to the query, and any
other value returns `{error, forbidden}`. Returns `{ok, Query}` with all filters applied, or
`{error, forbidden}`.
""".
-spec filter_query(module(), term(), #nr_context{}) -> {ok, term()} | {error, forbidden}.
filter_query(Resource, Query, #nr_context{actor = Actor, action = ActionName} = _Ctx) ->
    Policies = matching_policies(Resource, ActionName),
    case Policies of
        [] ->
            {ok, Query};
        _ when Actor =:= undefined ->
            {error, forbidden};
        _ ->
            apply_read_filters(Policies, Actor, Query)
    end.

matching_policies(Resource, ActionName) ->
    [
        P
     || #nr_policy{action = A} = P <- nova_resource:policies(Resource),
        A =:= ActionName orelse A =:= '_'
    ].

evaluate_mutation_policies([], _Actor, _Extra) ->
    ok;
evaluate_mutation_policies([#nr_policy{condition = Cond} | Rest], Actor, Extra) ->
    case Cond(Actor, Extra) of
        true -> evaluate_mutation_policies(Rest, Actor, Extra);
        _ -> {error, forbidden}
    end.

apply_read_filters([], _Actor, Query) ->
    {ok, Query};
apply_read_filters([#nr_policy{condition = Cond} | Rest], Actor, Query) ->
    case Cond(Actor, #{type => read}) of
        true ->
            apply_read_filters(Rest, Actor, Query);
        false ->
            {error, forbidden};
        FilterFun when is_function(FilterFun, 1) ->
            apply_read_filters(Rest, Actor, FilterFun(Query));
        _ ->
            {error, forbidden}
    end.
