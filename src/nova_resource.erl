-module(nova_resource).
-moduledoc ~"""
Behaviour for declaring a resource and accessors for its definition.

A resource is a kura schema module that also implements `resource/0`. The
records used in the definition (`#nr_action{}`, `#nr_policy{}`,
`#nr_notifier{}`, `#nr_aggregate{}`, `#nr_calculation{}` and the
`#nr_context{}` passed to actions) are in `include/nova_resource.hrl`.

The definition is read from `resource/0` on first use and cached in
`persistent_term` under `{nova_resource, Module}`. Call `invalidate_cache/1`
after changing a definition at runtime, for example after a code reload.
""".

-include("nova_resource.hrl").

-doc ~"""
Returns the resource definition.

- `repo` (required): the kura repo module used to run queries.
- `actions` (required): the `#nr_action{}` records the resource supports.
- `policies`: `#nr_policy{}` authorisation rules, see `m:nova_resource_policy`.
- `notifiers`: `#nr_notifier{}` records run after successful writes, see
  `m:nova_resource_notifier`.
- `aggregates`: `#nr_aggregate{}` records, see `m:nova_resource_aggregate`.
- `calculations`: `#nr_calculation{}` records; each adds a computed key to
  every record an action returns, except for destroy.
- `default_accept`: fields cast by an action whose `accept` is not a list.
  An action with `accept = []` (the record default) casts no fields.
""".
-callback resource() ->
    #{
        repo := module(),
        actions := [#nr_action{}],
        policies => [#nr_policy{}],
        notifiers => [#nr_notifier{}],
        aggregates => [#nr_aggregate{}],
        calculations => [#nr_calculation{}],
        default_accept => [atom()]
    }.

-export([
    definition/1,
    actions/1,
    action/2,
    policies/1,
    notifiers/1,
    aggregates/1,
    calculations/1,
    repo/1,
    default_accept/1,
    invalidate_cache/1
]).

-define(CACHE_KEY(Mod), {nova_resource, Mod}).

-doc "Returns the resource definition map, calling `Resource:resource()` and caching the result on first use.".
-spec definition(module()) -> map().
definition(Resource) ->
    case persistent_term:get(?CACHE_KEY(Resource), undefined) of
        undefined ->
            Def = Resource:resource(),
            persistent_term:put(?CACHE_KEY(Resource), Def),
            Def;
        Cached ->
            Cached
    end.

-doc "Returns the resource's actions. Crashes if the definition has no `actions` key.".
-spec actions(module()) -> [#nr_action{}].
actions(Resource) ->
    maps:get(actions, definition(Resource)).

-doc "Looks up the action named `Name`. Returns `{error, not_found}` if there is none.".
-spec action(module(), atom()) -> {ok, #nr_action{}} | {error, not_found}.
action(Resource, Name) ->
    case lists:keyfind(Name, #nr_action.name, actions(Resource)) of
        false -> {error, not_found};
        Action -> {ok, Action}
    end.

-doc "Returns the resource's policies, or `[]` when none are defined.".
-spec policies(module()) -> [#nr_policy{}].
policies(Resource) ->
    maps:get(policies, definition(Resource), []).

-doc "Returns the resource's notifiers, or `[]` when none are defined.".
-spec notifiers(module()) -> [#nr_notifier{}].
notifiers(Resource) ->
    maps:get(notifiers, definition(Resource), []).

-doc "Returns the resource's aggregates, or `[]` when none are defined.".
-spec aggregates(module()) -> [#nr_aggregate{}].
aggregates(Resource) ->
    maps:get(aggregates, definition(Resource), []).

-doc "Returns the resource's calculations, or `[]` when none are defined.".
-spec calculations(module()) -> [#nr_calculation{}].
calculations(Resource) ->
    maps:get(calculations, definition(Resource), []).

-doc "Returns the resource's repo module. Crashes if the definition has no `repo` key.".
-spec repo(module()) -> module().
repo(Resource) ->
    maps:get(repo, definition(Resource)).

-doc "Returns the resource's default accepted fields, or `[]` when none are defined.".
-spec default_accept(module()) -> [atom()].
default_accept(Resource) ->
    maps:get(default_accept, definition(Resource), []).

-doc "Drops the cached definition so the next call reads `Resource:resource()` again. Returns `true` if a cached definition was removed, `false` otherwise.".
-spec invalidate_cache(module()) -> boolean().
invalidate_cache(Resource) ->
    persistent_term:erase(?CACHE_KEY(Resource)).
