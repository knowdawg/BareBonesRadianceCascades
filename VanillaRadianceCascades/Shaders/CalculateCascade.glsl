#[compute]
#version 450

layout(local_size_x = 32, local_size_y = 32, local_size_z = 1) in;

layout(set = 0, binding = 0, rgba32f) uniform writeonly image2D outputBuffer;

layout(set = 0, binding = 1, std430) readonly buffer Params {
    int c0ProbeSize; //how wide (and tall) the first cascade's raycasts take up on the output texture
    int c0RayLength;
    int cascadeIndex; //TODO: TURN INTO A PUSH CONSTANT
};


// Get the scale factor for a ray
float ray_scale(int cIndex) {
    if (cIndex <= 0) return 0.0;
    return float(1 << (2 * cIndex)); //Four times the ray length per cascade
}

// Get the start & end offset for a ray (it will start and finish this far away from its probe)
vec2 ray_interval() {
    return c0RayLength * vec2(ray_scale(cascadeIndex), ray_scale(cascadeIndex + 1));
}


vec4 ray_march(vec2 origin, vec2 dir, vec2 interval){
    //Ray march code here, start and stop at ray_interval()
    //If the ray hits something, then the then alpha should be 0.0
}

void main(){
    const float PI = 3.1415926535;

    ivec2 rayCoord = ivec2(gl_GlobalInvocationID.xy);
    ivec2 size = imageSize(outputBuffer);

    if(rayCoord.x < 0 || rayCoord.y < 0 || rayCoord.x >= size.x || rayCoord.y >= size.y) return; //Out of bounds

    int numOfRays = (c0ProbeSize * c0ProbeSize) << (2 * cascadeIndex); //Number of rays TOTAL in each probe. 4 times more per cascade
    int probeSize = c0ProbeSize << cascadeIndex; //The WIDTH (and hieght) of each probe. 2 times the width per cascade
    ivec2 probeCoord = ivec2(floor(vec2(rayCoord) / float(probeSize)));
    ivec2 probePos = (probeCoord * probeSize) + ivec2(probeSize >> 1);

    //get the direction of the ray based on rayCoord
    ivec2 localRayCoord = rayCoord % ivec2(probeSize); //get the local rayCoord in my probe
    int dirIndex = localRayCoord.x + (localRayCoord.y * probeSize); // get the index so I can be turned into an angle
    float angle = 2.0 * PI * ((float(dirIndex) + 0.5) / float(numOfRays));
    vec2 dir = vec2(cos(angle), sin(angle));

    //Ray March!
    vec4 radiance = ray_march(vec2(probePos), dir, ray_interval());

    imageStore(outputBuffer, rayCoord, radiance);
}