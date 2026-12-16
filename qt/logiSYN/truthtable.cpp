/**
 * @file truthtable.cpp
 * @brief TruthTable, its TableBuilder / TableWorker, and the TruthTableGate placeholder.
 */

#include "truthtable.h"
#include <QDebug>
#include <algorithm>
#include <stdexcept>
#include <unordered_map>
#include "Simulator.h"

//===========================================================================
// TruthTable
//===========================================================================
TruthTable::TruthTable(std::size_t inputs, std::size_t outputs, uint64_t delay)
    : inputs_(inputs), outputs_(outputs), delay_(delay)
{
    if (inputs > kMaxTableInputs)
        throw std::invalid_argument("TruthTable: too many inputs");
    values_.assign(rows() * outputs, LogicValue::UNKNOWN);
}

//===========================================================================
// TableWorker
//===========================================================================
TableWorker::TableWorker(const Module & module, TruthTable & table, std::size_t first,
                         std::size_t last, std::atomic< bool > & failed)
    : module_(module), table_(table), first_(first), last_(last), failed_(failed)
{
}

//oh my gawed peetah
void TableWorker::run()
{
    //catch exceptions coming from qthreadpool
    try
    {
        //sim per thread worker
        Simulator sim;
        std::vector< Input * > drivers;
        std::vector< Net * > ins, outs;

		//input
		for (std::size_t i = 0; i < table_.inputs(); ++i)
        {
            Net & net = sim.addNet("in" + std::to_string(i));
            ins.push_back(&net);
            drivers.push_back(&sim.addInput(&net, "drive" + std::to_string(i)));
        }
		
		//output
        for (std::size_t o = 0; o < table_.outputs(); ++o)
            outs.push_back(&sim.addNet("out" + std::to_string(o)));
        sim.instantiate(module_, ins, outs, "u");

		
        for (std::size_t row = first_; row < last_; ++row)
        {
            for (std::size_t i = 0; i < drivers.size(); ++i)
                sim.setInput(*drivers[i], (row >> i) & 1 ? LogicValue::HIGH : LogicValue::LOW);
            if (sim.runUntilIdle() != Simulator::Result::Idle)
            {
                failed_ = true;
                return;
            }
            for (std::size_t o = 0; o < outs.size(); ++o)
                table_.set(row, o, outs[o]->getValue());
        }
    }
    catch (const std::exception & e)
    {
        qWarning() << "[TableWorker::run]:" << e.what();
        failed_ = true;
    }
}

//===========================================================================
// TableBuilder
//===========================================================================
TableBuilder::TableBuilder()
{
    pool_.setMaxThreadCount(kTableThreads);
}

std::shared_ptr< const TruthTable > TableBuilder::build(const Module & module)
{
    const std::size_t k = module.inputPorts().size();
    const std::size_t m = module.outputPorts().size();
    if (k > kMaxTableInputs)
        return nullptr;

    //compute longest gate chain to measure maximum unit delay
    Simulator probe;
    std::vector< Net * > ins, outs;
    for (std::size_t i = 0; i < k; ++i)
        ins.push_back(&probe.addNet("in" + std::to_string(i)));
    for (std::size_t o = 0; o < m; ++o)
        outs.push_back(&probe.addNet("out" + std::to_string(o)));
    probe.instantiate(module, ins, outs, "u");
	//applies proper timing delay
    probe.initialize();

    //pending -> next, pending is treated a the inputs for next and so on until
	//reaching the output
    const std::vector< Gate * > gates = probe.gates();
    std::unordered_map< const Gate *, std::size_t > index;
	
    for (std::size_t i = 0; i < gates.size(); ++i)
        index[gates[i]] = i;
	
    std::vector< std::vector< std::size_t > > next(gates.size());
    std::vector< std::size_t > pending(gates.size(), 0);
	
    for (std::size_t i = 0; i < gates.size(); ++i)
        for (const Net * out : gates[i]->getOutputs())
            if (out)
                for (const Gate * reader : out->getSinks())
                {
                    next[i].push_back(index.at(reader));
                    ++pending[index.at(reader)];
                }

	//ignore DAG components, finish[i] returns longest chain of gates for selected custom circuit
    std::vector< uint64_t > finish(gates.size(), 0);
    std::vector< std::size_t > ready;
    for (std::size_t i = 0; i < gates.size(); ++i)
        if (pending[i] == 0)
            ready.push_back(i);
    std::size_t taken = 0;
    while (!ready.empty())
    {
        const std::size_t i = ready.back();
        ready.pop_back();
        ++taken;
		//finish[i] held its start
        finish[i] += std::max(gates[i]->riseDelay(), gates[i]->fallDelay());   
        for (std::size_t s : next[i])
        {
            finish[s] = std::max(finish[s], finish[i]);
            if (--pending[s] == 0)
                ready.push_back(s);
        }
    }
	
    if (taken != gates.size())
        return nullptr;

    //n = the longest chain ending at a gate that drives an output port
    uint64_t delay = 0;
    for (const Net * out : outs)
        for (const Net::Driver & d : out->getDrivers())
            if (d.gate)
                delay = std::max(delay, finish[index.at(d.gate)]);

    auto table = std::make_shared< TruthTable >(k, m, delay);
    std::atomic< bool > failed{ false };
    const std::size_t rows = table->rows();

	//fixed min of 2^2 or 2 inputs at least
  
    if (rows > 2)
    {
        //divide size into quarters for 4 constant threads
        for (std::size_t t = 0; t < kTableThreads; ++t)
			//pool auto-deletes workers /shrug
            pool_.start(new TableWorker(module, *table, t * rows / kTableThreads,
                                        (t + 1) * rows / kTableThreads, failed));    
        pool_.waitForDone();
    }
    else
        TableWorker(module, *table, 0, rows, failed).run();

    if (failed)
        return nullptr;
    return table;
}

//===========================================================================
// TruthTableGate
//===========================================================================
TruthTableGate::TruthTableGate(std::shared_ptr< const TruthTable > table, std::vector< Net * > inputs,
                               std::vector< Net * > outputs, std::string name)
    : Gate(std::move(inputs), std::move(outputs), std::move(name)), table_(std::move(table))
{
    //throws here, gate substitute automatically destroys itself in sim
    if (!table_)
        throw std::invalid_argument("TruthTableGate: no table");
    if (numInputs() != table_->inputs() || numOutputs() != table_->outputs())
        throw std::invalid_argument("TruthTableGate: pin counts do not match the table");

    //every output change takes n ticks
    const uint32_t n = static_cast< uint32_t >(table_->delay());
    setFixedDelays(n, n, n);
}

void TruthTableGate::computeOutputs(std::vector< LogicValue > & out)
{
    std::size_t row = 0;
    for (std::size_t i = 0; i < numInputs(); ++i)
    {
        const LogicValue v = readInput_(i);
        if (v == LogicValue::HIGH)
            row |= std::size_t{ 1 } << i;
        else if (v != LogicValue::LOW)
        {
			//any Z value input leaves no row to read, ignore
            std::fill(out.begin(), out.end(), LogicValue::UNKNOWN);    
            return;
        }
    }
    index_ = row;
    for (std::size_t o = 0; o < out.size(); ++o)
        out[o] = table_->at(row, o);
}
