/**
 * @file input_wrapper.h
 * @brief Carrier for one INPUT switch from the canvas.
 */

#ifndef INPUT_WRAPPER_H
#define INPUT_WRAPPER_H
#include <string>
/**
 * @struct InputWrapper
 * @brief One INPUT item from the canvas (QML -> C++).
 */
struct InputWrapper
{
    std::string name;   ///< The INPUT's label ("A"); SimWrapper::set_input() finds it by this.
    std::string net;    ///< The net it drives.
    bool value;         ///< Switch position when the circuit is built.
};
#endif // INPUT_WRAPPER_H
