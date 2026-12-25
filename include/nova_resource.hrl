-ifndef(NOVA_RESOURCE_HRL).
-define(NOVA_RESOURCE_HRL, true).

-include_lib("kura/include/kura.hrl").

-record(nr_context, {
    actor = undefined :: term(),
    repo :: module(),
    resource :: module(),
    action :: atom(),
    tenant = undefined :: term(),
    opts = #{} :: map()
}).

-record(nr_action, {
    name :: atom(),
    type :: create | read | update | destroy,
    accept = [] :: [atom()],
    require = [] :: [atom()],
    changes = [] :: [
        fun((#kura_changeset{}, #nr_context{}) -> #kura_changeset{})
    ],
    validations = [] :: [fun((#kura_changeset{}) -> #kura_changeset{})],
    after_save = [] :: [fun((map(), map(), #nr_context{}) -> term())]
}).

-record(nr_policy, {
    action :: atom() | '_',
    condition :: fun((term(), map()) -> true | false | fun((term()) -> term()))
}).

-record(nr_notifier, {
    action :: atom() | '_',
    type :: pubsub | callback,
    target :: atom() | fun()
}).

-record(nr_aggregate, {
    name :: atom(),
    type :: count | sum | avg | min | max,
    field :: atom() | '*',
    filter = undefined :: term()
}).

-record(nr_calculation, {
    name :: atom(),
    type :: atom(),
    fun_ :: fun((map()) -> term())
}).

-endif.
