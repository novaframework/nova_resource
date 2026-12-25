-module(fake_driver).

-export([query/5, query_on/4, transaction/4, ensure_database/1, probe_pool/1]).

query(_PoolMod, _Pool, SQL, Params, _Opts) ->
    Statement = iolist_to_binary(SQL),
    put(fake_driver_queries, queries() ++ [{Statement, Params}]),
    Rows =
        case get(fake_driver_rows) of
            undefined -> [];
            Stored -> Stored
        end,
    #{command => command(Statement), num_rows => length(Rows), rows => Rows}.

command(<<"SELECT", _/binary>>) -> select;
command(<<"UPDATE", _/binary>>) -> update;
command(<<"DELETE", _/binary>>) -> delete;
command(<<"INSERT", _/binary>>) -> insert.

query_on(_Conn, SQL, Params, Opts) ->
    query(undefined, undefined, SQL, Params, Opts).

transaction(_PoolMod, _Pool, Fun, _Opts) ->
    Fun().

ensure_database(_Config) ->
    ok.

probe_pool(_Pool) ->
    ok.

queries() ->
    case get(fake_driver_queries) of
        undefined -> [];
        Queries -> Queries
    end.
