#pragma once

struct EyeDirection
{
    float right;
    float forward;
    float up;
};

bool ReadEyeDirection(EyeDirection& direction);
void SetEyeLayerAttachedCallback(void (*callback)());
