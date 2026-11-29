/**
 * @file storage_wrapper.h
 * @brief Compatibility alias: the wrapper now carries every non-BuiltinGate part.
 * @deprecated Include component_wrapper.h and use ComponentWrapper.
 */

#ifndef STORAGE_WRAPPER_H
#define STORAGE_WRAPPER_H
#include "component_wrapper.h"
/// Old name of ComponentWrapper.
using StorageWrapper = ComponentWrapper;
#endif // STORAGE_WRAPPER_H
