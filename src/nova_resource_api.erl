-module(nova_resource_api).
-moduledoc ~"""
Auto-generates Nova route entries for a resource's CRUD actions.

Given a resource module, generates a Nova route group map with REST
endpoints for the resource's defined actions.

## Generated Routes

| Action Type | Method | Path                    |
|-------------|--------|-------------------------|
| read        | GET    | /resources              |
| read (by id)| GET    | /resources/:id          |
| create      | POST   | /resources              |
| update      | PUT    | /resources/:id          |
| destroy     | DELETE | /resources/:id          |

These paths belong to the primary action of each type: the action named
after its type (`update` for update actions, and so on), or the first action
of that type when none is. Every other action gets the same method with its
name added, so each route is unique:

| Action Type | Method | Path                       |
|-------------|--------|----------------------------|
| read        | GET    | /resources/publish         |
| read (by id)| GET    | /resources/publish/:id     |
| create      | POST   | /resources/publish         |
| update      | PUT    | /resources/:id/publish     |
| destroy     | DELETE | /resources/:id/publish     |

## Example

```erlang
%% In your router:
nova_resource_api:routes(my_user_resource, #{
    prefix => <<"/api/users">>,
    security => fun my_auth:require_authenticated/1,
    fields => [id, email, name]
})
```
""".

-include("nova_resource.hrl").
-include_lib("kura/include/kura.hrl").

-export([routes/2, handle/3]).

-doc """
Generate a Nova route group map for a resource.

Options: `prefix` (default `/` followed by the resource's table name),
`security` (default `false`), `plugins` (default `[]`) and `fields`, the
record fields included in responses (default `[]`, every field).
""".
-spec routes(module(), map()) -> map().
routes(Resource, Opts) ->
    Prefix = maps:get(prefix, Opts, resource_prefix(Resource)),
    Security = maps:get(security, Opts, false),
    Plugins = maps:get(plugins, Opts, []),
    Actions = nova_resource:actions(Resource),
    Routes = lists:flatmap(
        fun(#nr_action{name = Name, type = Type}) ->
            routes_for_action(Resource, Name, Type, suffix(Name, Type, Actions), Opts)
        end,
        Actions
    ),
    #{
        prefix => Prefix,
        security => Security,
        plugins => Plugins,
        routes => Routes
    }.

-doc "Generic handler that dispatches to nova_resource_action.".
-spec handle(module(), atom(), map()) -> term().
handle(Resource, ActionName, Req) ->
    handle(Resource, ActionName, Req, []).

handle(Resource, ActionName, Req, Fields) ->
    Repo = nova_resource:repo(Resource),
    Actor = maps:get(auth_data, Req, undefined),
    Ctx = #nr_context{
        actor = Actor,
        repo = Repo,
        resource = Resource,
        action = ActionName
    },
    {ok, Action} = nova_resource:action(Resource, ActionName),
    case Action#nr_action.type of
        read -> handle_read(Resource, ActionName, Req, Ctx, Fields);
        create -> handle_create(Resource, ActionName, Req, Ctx, Fields);
        update -> handle_update(Resource, ActionName, Req, Ctx, Fields);
        destroy -> handle_destroy(Resource, ActionName, Req, Ctx)
    end.

%%----------------------------------------------------------------------
%% Internal: route generation
%%----------------------------------------------------------------------

routes_for_action(Resource, Name, Type, Suffix, Opts) ->
    Fields = maps:get(fields, Opts, []),
    Handler = fun(Req) -> handle(Resource, Name, Req, Fields) end,
    [{Path, Handler, #{methods => [Method]}} || {Path, Method} <- paths(Type, Suffix)].

suffix(Name, Type, Actions) ->
    case primary(Type, Actions) of
        Name -> ~"";
        _ -> <<"/", (atom_to_binary(Name))/binary>>
    end.

primary(Type, Actions) ->
    Names = [N || #nr_action{name = N, type = T} <- Actions, T =:= Type],
    case lists:member(Type, Names) of
        true -> Type;
        false -> hd(Names)
    end.

paths(read, Suffix) -> [{Suffix, get}, {<<Suffix/binary, "/:id">>, get}];
paths(create, Suffix) -> [{Suffix, post}];
paths(update, Suffix) -> [{<<"/:id", Suffix/binary>>, put}];
paths(destroy, Suffix) -> [{<<"/:id", Suffix/binary>>, delete}].

%%----------------------------------------------------------------------
%% Internal: request handling
%%----------------------------------------------------------------------

handle_read(Resource, ActionName, Req, Ctx, Fields) ->
    case id(Resource, Req) of
        none -> read(Resource, ActionName, #{}, Ctx, Fields);
        {ok, Id} -> read(Resource, ActionName, #{get => Id}, Ctx, Fields);
        error -> {json, 404, #{}, #{<<"error">> => <<"not found">>}}
    end.

read(Resource, ActionName, Input, Ctx, Fields) ->
    case nova_resource_action:run(Resource, ActionName, Input, Ctx) of
        {ok, Records} when is_list(Records) ->
            {json, #{<<"data">> => [serialize(R, Fields) || R <- Records]}};
        {ok, Record} when is_map(Record) ->
            {json, #{<<"data">> => serialize(Record, Fields)}};
        {error, not_found} ->
            {json, 404, #{}, #{<<"error">> => <<"not found">>}};
        {error, forbidden} ->
            {json, 403, #{}, #{<<"error">> => <<"forbidden">>}};
        {error, _} ->
            {json, 500, #{}, #{<<"error">> => <<"internal error">>}}
    end.

handle_create(Resource, ActionName, Req, Ctx, Fields) ->
    Params = maps:get(json, Req, #{}),
    case nova_resource_action:run(Resource, ActionName, #{params => Params}, Ctx) of
        {ok, Record} ->
            {json, 201, #{}, #{<<"data">> => serialize(Record, Fields)}};
        {error, #kura_changeset{} = CS} ->
            Errors = format_changeset_errors(CS),
            {json, 422, #{}, #{<<"errors">> => Errors}};
        {error, forbidden} ->
            {json, 403, #{}, #{<<"error">> => <<"forbidden">>}};
        {error, _} ->
            {json, 500, #{}, #{<<"error">> => <<"internal error">>}}
    end.

handle_update(Resource, ActionName, Req, Ctx, Fields) ->
    Params = maps:get(json, Req, #{}),
    case fetch(Resource, Req) of
        {ok, Record} ->
            case
                nova_resource_action:run(
                    Resource, ActionName, #{record => Record, params => Params}, Ctx
                )
            of
                {ok, Updated} ->
                    {json, #{<<"data">> => serialize(Updated, Fields)}};
                {error, #kura_changeset{} = CS} ->
                    Errors = format_changeset_errors(CS),
                    {json, 422, #{}, #{<<"errors">> => Errors}};
                {error, forbidden} ->
                    {json, 403, #{}, #{<<"error">> => <<"forbidden">>}};
                {error, _} ->
                    {json, 500, #{}, #{<<"error">> => <<"internal error">>}}
            end;
        {error, not_found} ->
            {json, 404, #{}, #{<<"error">> => <<"not found">>}};
        {error, _} ->
            {json, 500, #{}, #{<<"error">> => <<"internal error">>}}
    end.

handle_destroy(Resource, ActionName, Req, Ctx) ->
    case fetch(Resource, Req) of
        {ok, Record} ->
            case
                nova_resource_action:run(
                    Resource, ActionName, #{record => Record}, Ctx
                )
            of
                {ok, _} ->
                    {status, 204};
                {error, forbidden} ->
                    {json, 403, #{}, #{<<"error">> => <<"forbidden">>}};
                {error, _} ->
                    {json, 500, #{}, #{<<"error">> => <<"internal error">>}}
            end;
        {error, not_found} ->
            {json, 404, #{}, #{<<"error">> => <<"not found">>}};
        {error, _} ->
            {json, 500, #{}, #{<<"error">> => <<"internal error">>}}
    end.

fetch(Resource, Req) ->
    case id(Resource, Req) of
        {ok, Id} -> kura_repo_worker:get(nova_resource:repo(Resource), Resource, Id);
        _ -> {error, not_found}
    end.

id(Resource, Req) ->
    case maps:get(bindings, Req, #{}) of
        #{~"id" := Raw} ->
            Key = kura_schema:primary_key(Resource),
            case kura_types:cast(maps:get(Key, kura_schema:field_types(Resource)), Raw) of
                {ok, Id} -> {ok, Id};
                {error, _} -> error
            end;
        _ ->
            none
    end.

%%----------------------------------------------------------------------
%% Internal: serialization
%%----------------------------------------------------------------------

serialize(Record, []) ->
    maps:fold(
        fun(K, V, Acc) ->
            Acc#{atom_to_binary(K, utf8) => to_json_value(V)}
        end,
        #{},
        Record
    );
serialize(Record, Fields) ->
    lists:foldl(
        fun(F, Acc) ->
            case maps:get(F, Record, undefined) of
                undefined -> Acc;
                V -> Acc#{atom_to_binary(F, utf8) => to_json_value(V)}
            end
        end,
        #{},
        Fields
    ).

to_json_value(V) when is_binary(V) -> V;
to_json_value(V) when is_integer(V) -> V;
to_json_value(V) when is_float(V) -> V;
to_json_value(V) when is_boolean(V) -> V;
to_json_value(V) when is_atom(V) -> atom_to_binary(V, utf8);
to_json_value(V) when is_list(V) -> [to_json_value(E) || E <- V];
to_json_value(V) when is_map(V) -> V;
to_json_value(V) -> iolist_to_binary(io_lib:format("~p", [V])).

format_changeset_errors(#kura_changeset{errors = Errors}) ->
    maps:from_list([{atom_to_binary(F, utf8), M} || {F, M} <- Errors]).

resource_prefix(Resource) ->
    Table = Resource:table(),
    <<"/", Table/binary>>.
