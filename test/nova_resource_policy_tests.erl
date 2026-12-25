-module(nova_resource_policy_tests).

-include_lib("eunit/include/eunit.hrl").
-include_lib("nova_resource/include/nova_resource.hrl").

unexpected_return_test() ->
    Ctx = #nr_context{actor = #{id => 1}, repo = fake_repo, resource = test_guarded, action = read},
    ?assertEqual({error, forbidden}, nova_resource_policy:filter_query(test_guarded, query, Ctx)).
