defmodule RestoSheetAI.AI.Provider do
  @moduledoc false

  @callback run(String.t(), map(), keyword()) ::
              {:ok, %{assistant_text: String.t(), tool_calls: list(map()), metadata: map()}}
              | {:error, term()}
end
