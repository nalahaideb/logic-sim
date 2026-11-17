#ifndef STORAGE_WRAPPER_H
#define STORAGE_WRAPPER_H
#include <string>
#include <vector>
#include "Net.h"

//for carrying flip-flop / latch data from QML -> QT (see FlipFlop.h / Latch.h for pin order)
struct StorageWrapper
{
    //"dff" inputs = (inputs {D, CLK})
    //"latch" inputs = (inputs {D, EN})
    //outputs {Q, QN}
    std::string kind;
    std::vector< Net * > inputs;
    std::vector< Net * > outputs;
};
#endif // STORAGE_WRAPPER_H
