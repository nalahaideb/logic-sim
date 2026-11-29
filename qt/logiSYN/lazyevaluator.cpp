/**
 * @file lazyevaluator.cpp
 * @brief LazyEvaluator: the canvas preview (guaranteed values only).
 */

#include "lazyevaluator.h"
#include <algorithm>
#include <functional>
#include <queue>

namespace
{
    /// A gate input reads a floating (HIGHZ) net as UNKNOWN.
    LogicValue as_input(LogicValue v)
    {
        return v == LogicValue::HIGHZ ? LogicValue::UNKNOWN : v;
    }

    /**
     * @brief Output of one basic gate (4-state logic).
     * @param kind @c "not", @c "buf", or an N-input fold (@c "and", @c "nand", @c "or", ...).
     * @param in   Input values; HIGHZ reads as UNKNOWN.
     * @return The output; UNKNOWN for an unknown kind or no inputs.
     */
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

    /// Pin @p i of @p in, or HIGHZ (unconnected) if the canvas sent fewer pins.
    LogicValue pin(const std::vector< LogicValue > & in, std::size_t i)
    {
        return i < in.size() ? in[i] : LogicValue::HIGHZ;
    }

    // The complex components below mirror computeOutputs() in src/Adder.cpp, src/Mux.cpp and
    // src/Shifter.cpp, so the preview shows exactly what the simulator would settle to.

    /**
     * @brief Adder outputs: <tt>{A0..An-1, B0..Bn-1, CIN} -> {S0..Sn-1, COUT}</tt>.
     *
     * Ripples the carry with 4-state logic, so a bit stays known whenever its inputs decide it.
     * An unconnected (HIGHZ) CIN is "no carry", as in the core.
     */
    std::vector< LogicValue > compute_adder(const LazyGate & g, const std::vector< LogicValue > & in)
    {
        const std::size_t n = g.size;
        std::vector< LogicValue > out(n + 1, LogicValue::UNKNOWN);
        LogicValue carry = pin(in, 2 * n);
        carry = (carry == LogicValue::HIGHZ) ? LogicValue::LOW : as_input(carry);
        for (std::size_t i = 0; i < n; ++i)
        {
            const LogicValue a = as_input(pin(in, i));
            const LogicValue b = as_input(pin(in, i + n));
            out[i] = a ^ b ^ carry;
            carry = (a & b) | (a & carry) | (b & carry);
        }
        out[n] = carry;
        return out;
    }

    /// Smallest k with 2^k >= n: select / shift-amount lines for @p n inputs or bits.
    std::size_t select_bits(std::size_t n)
    {
        std::size_t k = 0;
        while (k < 64 && (std::size_t{ 1 } << k) < n)
            ++k;
        return k;
    }

    /**
     * @brief Mux outputs: <tt>{D0[..], D1[..], ..., S0..Sk-1} -> {Y0..Yb-1}</tt>.
     *
     * With unknown select bits an output bit is known only if every input the select lines
     * might pick agrees on it; a select value past the last input makes everything UNKNOWN.
     */
    std::vector< LogicValue > compute_mux(const LazyGate & g, const std::vector< LogicValue > & in)
    {
        const std::size_t w = g.width, b = g.bit_width, k = select_bits(w);
        std::vector< LogicValue > out(b, LogicValue::UNKNOWN);
        std::size_t chosen = 0, unknown_bits = 0;
        for (std::size_t s = 0; s < k; ++s)
        {
            const LogicValue v = as_input(pin(in, w * b + s));
            if (v == LogicValue::HIGH)
                chosen |= std::size_t{ 1 } << s;
            else if (v == LogicValue::UNKNOWN)
                unknown_bits |= std::size_t{ 1 } << s;
        }
        if ((chosen | unknown_bits) >= w)
            return out;
        for (std::size_t bit = 0; bit < b; ++bit)
        {
            LogicValue result = as_input(pin(in, chosen * b + bit));
            for (std::size_t i = 0; i < w && unknown_bits && result != LogicValue::UNKNOWN; ++i)
            {
                if ((i & ~unknown_bits) != chosen)
                    continue;
                if (as_input(pin(in, i * b + bit)) != result)
                    result = LogicValue::UNKNOWN;
            }
            out[bit] = result;
        }
        return out;
    }

    /**
     * @brief Shifter outputs: <tt>{D0..Dn-1, S0..Sk-1} -> {Y0..Yn-1}</tt> for SLL / SRL / SRA / ROL / ROR.
     *
     * With unknown amount bits an output bit is known only if every amount the lines might
     * hold gives the same value.
     */
    std::vector< LogicValue > compute_shifter(const LazyGate & g, const std::vector< LogicValue > & in)
    {
        const std::size_t n = g.size, k = select_bits(n);
        auto shifted = [&](std::size_t i, std::size_t amount) -> LogicValue
        {
            if (g.op == "srl")
                return i + amount < n ? as_input(pin(in, i + amount)) : LogicValue::LOW;
            if (g.op == "sra")
                return i + amount < n ? as_input(pin(in, i + amount)) : as_input(pin(in, n - 1));
            if (g.op == "rol")
                return as_input(pin(in, (i + n - amount % n) % n));
            if (g.op == "ror")
                return as_input(pin(in, (i + amount) % n));
            return i >= amount ? as_input(pin(in, i - amount)) : LogicValue::LOW;   //sll
        };

        std::size_t amount = 0, unknown_bits = 0;
        for (std::size_t s = 0; s < k; ++s)
        {
            const LogicValue v = as_input(pin(in, n + s));
            if (v == LogicValue::HIGH)
                amount |= std::size_t{ 1 } << s;
            else if (v == LogicValue::UNKNOWN)
                unknown_bits |= std::size_t{ 1 } << s;
        }

        std::vector< LogicValue > out(n, LogicValue::UNKNOWN);
        const std::size_t amounts = std::size_t{ 1 } << k;
        for (std::size_t i = 0; i < n; ++i)
        {
            LogicValue result = shifted(i, amount);
            for (std::size_t a = 0; a < amounts && unknown_bits && result != LogicValue::UNKNOWN; ++a)
            {
                if ((a & ~unknown_bits) != amount)
                    continue;
                if (shifted(i, a) != result)
                    result = LogicValue::UNKNOWN;
            }
            out[i] = result;
        }
        return out;
    }

    /// One value per output of @p g (basic gates drive every output alike).
    std::vector< LogicValue > compute_all(const LazyGate & g, const std::vector< LogicValue > & in)
    {
        if (g.kind == "adder")
            return compute_adder(g, in);
        if (g.kind == "mux")
            return compute_mux(g, in);
        if (g.kind == "shifter")
            return compute_shifter(g, in);
        return std::vector< LogicValue >(g.outputs.size(), compute(g.kind, in));
    }

    /**
     * @brief Marks every node that sits on a cycle (an SCC of size > 1, or a self-loop).
     *
     * Tarjan's SCC algorithm, iterative so a long chain of gates can't overflow the stack.
     * @param adj Adjacency list: node -> nodes it feeds.
     * @return One flag per node.
     */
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
           kind == "nor" || kind == "xnor" || kind == "not" || kind == "buf" ||
           kind == "adder" || kind == "mux" || kind == "shifter";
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
            //undriven net = unconnected pin (HIGHZ): basic gates read it as UNKNOWN,
            //the adder reads an unconnected CIN as 0 (as the core does)
            if (drivers[in] == 0)
            {
                in_values.push_back(LogicValue::HIGHZ);
                continue;
            }
            auto it = values.find(in);
            in_values.push_back(it == values.end() ? LogicValue::UNKNOWN : it->second);
        }
        const std::vector< LogicValue > result = compute_all(g, in_values);
        for (std::size_t o = 0; o < g.outputs.size() && o < result.size(); ++o)
            if (single_driver(g.outputs[o]))
                values[g.outputs[o]] = result[o];

        for (std::size_t next : adj[node])
            if (!cyclic[next] && --pending[next] == 0)
                ready.push(next);
    }
    return values;
}
