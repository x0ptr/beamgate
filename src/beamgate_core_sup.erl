-module(beamgate_core_sup).
-behaviour(supervisor).
-export([start_link/0, init/1]).

start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

init([]) ->
    %% Restart later children when routing state is rebuilt.
    SupFlags = #{strategy => rest_for_one, intensity => 5, period => 10},

    ChildSpecs = [
        #{id => router,
          start => {beamgate_router, start_link, []},
          restart => permanent,
          type => worker},

        #{id => mgmt,
          start => {beamgate_mgmt, start_link, []},
          restart => permanent,
          type => worker},

        #{id => session_sup,
          start => {beamgate_session_sup, start_link, []},
          restart => permanent,
          type => supervisor}
    ],
    {ok, {SupFlags, ChildSpecs}}.