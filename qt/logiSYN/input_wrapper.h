#ifndef INPUT_WRAPPER_H
#define INPUT_WRAPPER_H
#include <string>
//for carrying data from QML -> QT
struct InputWrapper
{
    std::string name;
    std::string net;
    bool value;
};
#endif // INPUT_WRAPPER_H
