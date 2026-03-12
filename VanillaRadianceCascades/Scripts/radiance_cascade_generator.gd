extends Node
class_name RadianceCascadeGenerator

@export var outputSprite : Sprite2D

@export_group("Radiance Cascades Parameters")
@export var cascadeCount : int = 6
@export var initialCascadeProbeSize : int = 2
@export var initailCascadeRayLength : int = 1
@export var initialCascadeResolution : Vector2i = Vector2i(512, 512)

var rd : RenderingDevice

#First step: Raymarching from each probe to create each cascade
var cascadeShaderFile = preload("res://VanillaRadianceCascades/Shaders/CalculateCascade.glsl")
var cascadeShader : RID
var cascadePipeline : RID

#Secound step: Merge each cascades, highest angular resolution -> lowest angular resolution
var mergeShaderFile = preload("res://VanillaRadianceCascades/Shaders/MergeCascades.glsl")
var mergeShader : RID
var mergePipeline : RID

#Third Step: Calculate the radiance from all direction of the final probe layer
var integrateShaderFile = preload("res://VanillaRadianceCascades/Shaders/IntegrateCascade.glsl")
var integrateShader : RID
var integratePipeline : RID

#Keep track of image RID
var cascadeImageRIDs : Array[RID] = []
var finalOutputImageRID : RID

#Shader Uniforms
var finalOutputImageUniform : RDUniform

var cascadeImageUniformsBinding0 : Array[RDUniform]
var cascadeImageUniformsBinding1 : Array[RDUniform]

var workGroups : Vector3i

func _ready() -> void:
	setup()
	
	#Set the sprite texture equal to the final output
	var GI : Texture2DRD = Texture2DRD.new()
	GI.set_texture_rd_rid(finalOutputImageRID)
	if outputSprite:
		outputSprite.texture = GI

#Creates the images for each cascade as well as creates some unchanging uniforms
func setup():
	var imSize := initialCascadeResolution * initialCascadeProbeSize
	
	workGroups = Vector3i(0, 0, 1)
	workGroups.x = int(float(initialCascadeResolution.x * initialCascadeProbeSize) / 32.0)
	workGroups.y = int(float(initialCascadeResolution.y * initialCascadeProbeSize) / 32.0)
	#print("Work Groups: ", workGroups)
	
	#Boilerplate stuff
	rd = RenderingServer.get_rendering_device()
	
	cascadeShader = rd.shader_create_from_spirv(cascadeShaderFile.get_spirv())
	cascadePipeline = rd.compute_pipeline_create(cascadeShader)
	
	mergeShader = rd.shader_create_from_spirv(mergeShaderFile.get_spirv())
	mergePipeline = rd.compute_pipeline_create(mergeShader)
	
	integrateShader = rd.shader_create_from_spirv(integrateShaderFile.get_spirv())
	integratePipeline = rd.compute_pipeline_create(integrateShader)
	
	#Create the images, once for each cascade. Thier sizes are initialCascadeResolution * initialCascadeProbeSize
	for i in range(cascadeCount):
		var cascImage := Image.create_empty(imSize.x, imSize.y, false, Image.FORMAT_RGBAF);
		cascImage.fill(Color.BLACK)
		var imRID : RID = RenderingFunctions.getRIDImage(cascImage, rd)
		
		cascadeImageRIDs.append(imRID)
		
		#These are uniforms that do not change. Thus, they are create once and cached
		cascadeImageUniformsBinding0.append(RenderingFunctions.getUniformImage(imRID, 0))
		cascadeImageUniformsBinding1.append(RenderingFunctions.getUniformImage(imRID, 1))
	
	#create the image for the final output. The size is only initialCascadeResolution as this will merge all the probes in cascade0 into a single texel
	var finImage := Image.create_empty(initialCascadeResolution.x, initialCascadeResolution.y, false, Image.FORMAT_RGBAF);
	finImage.fill(Color.BLACK)
	finalOutputImageRID = RenderingFunctions.getRIDImage(finImage, rd)
	finalOutputImageUniform = RenderingFunctions.getUniformImage(finalOutputImageRID, 1)


func updateRC():
	"""Step one: execute the raymarching compute shader for each cascade"""
	for i in range(len(cascadeImageRIDs)):
		#Create the Uniforms
		var cascParamsData := PackedInt32Array([initialCascadeProbeSize, initailCascadeRayLength, i])
		var cascParams : RID = RenderingFunctions.getRIDStorageBufferInt(cascParamsData, rd)
		var cascParamUniform : RDUniform = RenderingFunctions.getUniformStorageBufferInt(cascParams, 3)
		
		var cascUniformSet : RID = rd.uniform_set_create([cascadeImageUniformsBinding0[i], cascParamUniform], cascadeShader, 0)
		var cascComputeList : int = rd.compute_list_begin()
		
		RenderingFunctions.executeComputeShader(workGroups, rd, cascComputeList, cascadePipeline, [cascUniformSet])
		
		#Maunaly free the RIDs
		rd.free_rid(cascUniformSet)
		rd.free_rid(cascParamUniform)
	
	"""Step 2: Merge cascades down (highest angular resolution -> lowest) until only cascade0 remains"""
	for i in range(len(cascadeImageRIDs) - 1, 0, -1):
		var mergeProbeSize : int = int(initialCascadeProbeSize * pow(2, i - 1))
		
		var mergeParamsData := PackedInt32Array([mergeProbeSize])
		var mergeParams := RenderingFunctions.getRIDStorageBufferInt(mergeParamsData, rd)
		var mergeParamUniform := RenderingFunctions.getUniformStorageBufferInt(mergeParams, 2)
		
		var mergeUniformSet : RID = rd.uniform_set_create([cascadeImageUniformsBinding0[i], cascadeImageUniformsBinding1[i-1], mergeParamUniform], mergeShader, 0)
		var mergeComputeList : int = rd.compute_list_begin()
		
		RenderingFunctions.executeComputeShader(workGroups, rd, mergeComputeList, mergePipeline, [mergeUniformSet])
		
		#Maunaly free the RIDs
		rd.free_rid(mergeUniformSet)
		rd.free_rid(mergeParams)
	
	"""Step 3: Integrate cascade0"""
	var intParamsData := PackedInt32Array([initialCascadeProbeSize])
	var intParams := RenderingFunctions.getRIDStorageBufferInt(intParamsData, rd)
	var intParamUniform := RenderingFunctions.getUniformStorageBufferInt(intParams, 2)
	
	var intUniformSet : RID = rd.uniform_set_create([cascadeImageUniformsBinding0[0], finalOutputImageUniform, intParamUniform], integrateShader, 0)
	var intComputeList : int = rd.compute_list_begin()
	
	var integrateWorkGroups := Vector3i(1.0, 1.0, 1.0)
	integrateWorkGroups.x = int(float(initialCascadeResolution.x) / 32.0)
	integrateWorkGroups.y = int(float(initialCascadeResolution.y) / 32.0)
	
	RenderingFunctions.executeComputeShader(integrateWorkGroups, rd, intComputeList, integratePipeline, [intUniformSet])
	
	#Maunaly free the RIDs
	rd.free_rid(intUniformSet)
	rd.free_rid(intParams)
