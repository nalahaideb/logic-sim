#ifndef SIMWRAPPER_H
#define SIMWRAPPER_H

#include <QObject>
#include <QQmlEngine>
#include "Simulator.h"
#include <QQmlApplicationEngine>

class SimWrapper
{
    //    Q_OBJECT
    QML_ELEMENT
public:
    // SimWrapper(const QQmlApplicationEngine * QML_sandbox)
    //     :sandbox_(QML_sandbox)
    // {}
    BuiltinGate::Type get_type(const std::string s);
    //needs type, net count

    SimWrapper();

    Simulator backend_simulator;

};

#endif // SIMWRAPPER_H
