-module(nova_resource_changeset).
-moduledoc "Builds the kura changeset for a create or update action.".

-include("nova_resource.hrl").
-include_lib("kura/include/kura.hrl").

-export([
    build/4
]).

-doc ~"""
Casts `Params` onto `Data` for `Resource` and runs the action's validations.

The fields cast are the action's `accept` list; if `accept` is not a list,
`nova_resource:default_accept/1` is used instead, and an empty list casts no
fields. When the action has `require` fields they are checked with
`kura_changeset:validate_required/2`. Each fun in `validations` is then
applied in order. The action's `changes` are not applied here.
""".
-spec build(module(), map(), map(), #nr_action{}) -> #kura_changeset{}.
build(Resource, Data, Params, #nr_action{
    accept = Accept, require = Require, validations = Validations
}) ->
    EffectiveAccept = effective_accept(Resource, Accept),
    CS0 = kura_changeset:cast(Resource, Data, Params, EffectiveAccept),
    CS1 =
        case Require of
            [] -> CS0;
            _ -> kura_changeset:validate_required(CS0, Require)
        end,
    apply_validations(CS1, Validations).

effective_accept(_Resource, []) ->
    [];
effective_accept(_Resource, Accept) when is_list(Accept), Accept =/= [] ->
    Accept;
effective_accept(Resource, _) ->
    nova_resource:default_accept(Resource).

apply_validations(CS, []) ->
    CS;
apply_validations(CS, [Fun | Rest]) ->
    apply_validations(Fun(CS), Rest).
