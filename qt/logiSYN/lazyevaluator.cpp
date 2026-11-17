#include "lazyevaluator.h"
#include <algorithm>
#include <functional>
#include <queue>

namespace
{
    //HIGHZ on a gate input reads as UNKNOWN
    LogicValue as_input(LogicValue v)
    {
        return v == LogicValue::HIGHZ ? LogicValue::UNKNOWN : v;
    }

    LogicValue compute(const std::string & kind, const std::vector< LogicValue > & in)
    {
        if (in.empty())
            return LogicValue::UNKNOWN;

        if (kind == "not")
            return ~as_input(in[0]);
        if (kind == "buf")
            return as_input(in[0]) & as_input(in[0]);   //0 -> 0, 1 -> 1, X/Z -> X

        //N-input folds; the Types.h operators already apply controlling values (0 & X = 0, 1 | X = 1)
        LogicValue acc = as_input(in[0]);
        bool invert = false;
        std::function< LogicValue(LogicValue, LogicValue) > op;
        if (kind == "and" || kind == "nand")
            op = [](LogicValue a, LogicValue b) { return a & b; };
        else if (kind == "or" || kind == "nor")
            op = [](LogicValue a, LogicValue b) { return a | b; };
        else if (kind == "xor" || kind == "xnor")
            op = [](LogicValue a, LogicValue b) { return a ^ b; };
        else
            return LogicValue::UNKNOWN;
        invert = (kind == "nand" || kind == "nor" || kind == "xnor");

        for (std::size_t i = 1; i < in.size(); ++i)
            acc = op(acc, as_input(in[i]));
        return invert ? ~acc : acc;
    }

    //tarjans SCC algorithm,
    //marks every node that sits on a cycle (SCC of size > 1, or a self-loop)
    std::vector< bool > on_cycle(const std::vector< std::vector< std::size_t > > & adj)
    {
        const std::size_t n = adj.size();
        const std::size_t none = static_cast< std::size_t >(-1);
        std::vector< std::size_t > index(n, none), low(n, 0);
        std::vector< bool > on_stack(n, false), cyclic(n, false);
        std::vector< std::size_t > stack;
        std::size_t counter = 0;

        //iterative DFS so a long chain of gates cannot blow the call stack
        for (std::size_t root = 0; root < n; ++root)
        {
            if (index[root] != none)
                continue;
            std::vector< std::pair< std::size_t, std::size_t > > work{ { root, 0 } };
            index[root] = low[root] = counter++;
            stack.push_back(root);
            on_stack[root] = true;

            while (!work.empty())
            {
                auto & [v, next] = work.back();
                if (next < adj[v].size())
                {
                    const std::size_t w = adj[v][next++];
                    if (index[w] == none)
                    {
                        index[w] = low[w] = counter++;
                        stack.push_back(w);
                        on_stack[w] = true;
                        work.push_back({ w, 0 });
                    }
                    else if (on_stack[w])
                        low[v] = std::min(low[v], index[w]);
                    continue;
                }

                //v is finished
                if (low[v] == index[v])
                {
                    std::vector< std::size_t > scc;
                    std::size_t w;
                    do
                    {
                        w = stack.back();
                        stack.pop_back();
                        on_stack[w] = false;
                        scc.push_back(w);
                    } while (w != v);

                    const bool self_loop =
                        std::find(adj[v].begin(), adj[v].end(), v) != adj[v].end();
                    if (scc.size() > 1 || self_loop)
                        for (std::size_t s : scc)
                            cyclic[s] = true;
                }
                const std::size_t finished = v;
                work.pop_back();
                if (!work.empty())
                {
                    const std::size_t parent = work.back().first;
                    low[parent] = std::min(low[parent], low[finished]);
                }
            }
        }
        return cyclic;
    }
}

bool LazyEvaluator::is_combinational(const std::string & kind)
{
    return kind == "and" || kind == "or" || kind == "xor" || kind == "nand" ||
           kind == "nor" || kind == "xnor" || kind == "not" || kind == "buf";
}

LazyEvaluator::Values LazyEvaluator::evaluate(const std::vector< std::string > & nets,
                                              const std::vector< LazyGate > & gates,
                                              const std::vector< std::pair< std::string, bool > > & inputs)
{
    Values values;
    for (const auto & n : nets)
        values[n] = LogicValue::UNKNOWN;

    //count drivers per net, more than one driver = contention, never evaluated
    std::unordered_map< std::string, int > drivers;
    for (const auto & [net, v] : inputs)
        ++drivers[net];
    for (const auto & g : gates)
        for (const auto & o : g.outputs)
            ++drivers[o];

    auto single_driver = [&](const std::string & net) { return drivers[net] == 1; };

    for (const auto & [net, v] : inputs)
        if (single_driver(net))
            values[net] = v ? LogicValue::HIGH : LogicValue::LOW;

    //graph over basic gates only, storage elements are sources whose outputs stay UNKNOWN
    //indices into gates
    std::vector< std::size_t > comb;
    //net -> comb nodes reading it
    std::unordered_map< std::string, std::vector< std::size_t > > readers;
    for (std::size_t i = 0; i < gates.size(); ++i)
    {
        if (!is_combinational(gates[i].kind))
            continue;
        const std::size_t node = comb.size();
        comb.push_back(i);
        for (const auto & in : gates[i].inputs)
            readers[in].push_back(node);
    }

    std::vector< std::vector< std::size_t > > adj(comb.size());
    for (std::size_t node = 0; node < comb.size(); ++node)
        for (const auto & out : gates[comb[node]].outputs)
        {
            auto it = readers.find(out);
            if (it != readers.end())
                adj[node].insert(adj[node].end(), it->second.begin(), it->second.end());
        }

    //gates on a loop are never evaluated (their outputs stay UNKNOWN)
    const std::vector< bool > cyclic = on_cycle(adj);

    //kahn's algorithm over the acyclic gates
    std::vector< std::size_t > pending(comb.size(), 0);
    for (std::size_t node = 0; node < comb.size(); ++node)
        if (!cyclic[node])
            for (std::size_t next : adj[node])
                if (!cyclic[next])
                    ++pending[next];

    std::queue< std::size_t > ready;
    for (std::size_t node = 0; node < comb.size(); ++node)
        if (!cyclic[node] && pending[node] == 0)
            ready.push(node);

    std::vector< LogicValue > in_values;
    while (!ready.empty())
    {
        const std::size_t node = ready.front();
        ready.pop();
        const LazyGate & g = gates[comb[node]];

        in_values.clear();
        for (const auto & in : g.inputs)
        {
            auto it = values.find(in);
            in_values.push_back(it == values.end() ? LogicValue::UNKNOWN : it->second);
        }
        const LogicValue result = compute(g.kind, in_values);
        for (const auto & out : g.outputs)
            if (single_driver(out))
                values[out] = result;

        for (std::size_t next : adj[node])
            if (!cyclic[next] && --pending[next] == 0)
                ready.push(next);
    }
    return values;
}
