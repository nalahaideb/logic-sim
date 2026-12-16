/**
 * @file truthtable.h
 * @brief Custom circuits as lookup tables: the table, the thread-pool builder that fills it,
 *        and the placeholder gate the simulator runs instead of the circuit's gates.
 */

#ifndef TRUTHTABLE_H
#define TRUTHTABLE_H

#include <QRunnable>
#include <QThreadPool>
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <memory>
#include <string>
#include <vector>
#include "Gate.h"
#include "Module.h"

/// Worker threads a TableBuilder uses; a table is split into this many parts.
constexpr int kTableThreads = 4;

/// Most input bits a circuit may have to get a table (2^16 = 65,536 rows).
constexpr std::size_t kMaxTableInputs = 16;

/**
 * @class TruthTable
 * @brief Every output of a combinational circuit for every combination of its inputs,
 *        plus the circuit's delay.
 *
 * Row @c r holds the outputs for the inputs whose bits spell @c r: input @c i (in the
 * Module's port order) is bit @c i.
 */
class TruthTable
{
public:
    TruthTable(std::size_t inputs, std::size_t outputs, uint64_t delay);

    std::size_t inputs() const { return inputs_; }
    std::size_t outputs() const { return outputs_; }
    std::size_t rows() const { return std::size_t{ 1 } << inputs_; }
    /// Ticks from an input change until the outputs show its result: the longest gate chain.
    uint64_t delay() const { return delay_; }

    LogicValue at(std::size_t row, std::size_t out) const { return values_[row * outputs_ + out]; }
    void set(std::size_t row, std::size_t out, LogicValue v) { values_[row * outputs_ + out] = v; }

private:
    std::size_t inputs_;
    std::size_t outputs_;
    uint64_t delay_;
    std::vector< LogicValue > values_;
};

/**
 * @class TableWorker
 * @brief Fills rows [first, last) of a TruthTable, on a TableBuilder thread, by running the
 *        circuit in a Simulator of its own for each row.
 */
class TableWorker : public QRunnable
{
public:
    /// @param failed Set if a row does not settle.
    TableWorker(const Module & module, TruthTable & table,
				std::size_t first, std::size_t last,
                std::atomic< bool > & failed);

    void run() override;

private:
    const Module & module_;
    TruthTable & table_;
    std::size_t first_;
    std::size_t last_;
    std::atomic< bool > & failed_;
};

/**
 * @class TableBuilder
 * @brief Builds TruthTables: the manager of a QThreadPool of kTableThreads TableWorkers.
 *
 * A table with more than 2 rows is split into kTableThreads equal parts (with 4 threads,
 * quarters), one TableWorker each; a smaller one is filled on the calling thread.
 */
class TableBuilder
{
public:
    TableBuilder();

    /**
     * @brief Builds the table of a combinational Module, blocking until it is done.
     *
     * The delay is the longest chain of gates ending at an output port, each counted with its
     * delay under the Simulator's default timing model (one tick per gate).
     *
     * @return nullptr if the module has more than kMaxTableInputs inputs, a loop, or a row
     *         that does not settle.
     */
    std::shared_ptr< const TruthTable > build(const Module & module);

private:
    QThreadPool pool_;
};

/**
 * @class TruthTableGate
 * @brief A custom circuit as one gate: looks its outputs up in a shared TruthTable.
 *
 * Holds a pointer to the table (shared by every copy of the circuit), the row its inputs last
 * selected (index()), and through the table the circuit's delay n. An input change produces
 * its result n ticks later. Like every built-in gate the delay is inertial: if the inputs
 * change again before then, the earlier result is dropped and only the newer one arrives.
 * If any input is X or Z, every output is X.
 */
class TruthTableGate : public Gate
{
public:
    /// @throws std::invalid_argument if @p table is null or the pin counts do not match it.
    TruthTableGate(std::shared_ptr< const TruthTable > table, std::vector< Net * > inputs,
                   std::vector< Net * > outputs, std::string name);

    /// Row the inputs last selected (unchanged while an input is X or Z).
    std::size_t index() const { return index_; }

    void computeOutputs(std::vector< LogicValue > & out) override;
    uint32_t intrinsicStages() const override { return static_cast< uint32_t >(table_->delay()); }
    const char * typeName() const override { return "table"; }

private:
    std::shared_ptr< const TruthTable > table_;
    std::size_t index_ = 0;
};

#endif // TRUTHTABLE_H
