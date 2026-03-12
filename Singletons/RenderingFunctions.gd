extends Node

"""Boilerplate Rendering API Funcions"""

#note, this does not free any RID's. All RID's that you want to be free'd should be free'd manualy
func executeComputeShader(workGroup : Vector3i, rd : RenderingDevice, computeList : int, pipeline : RID, uniformSetArray : Array[RID]):
	rd.compute_list_bind_compute_pipeline(computeList, pipeline)
	for i in range(len(uniformSetArray)):
		rd.compute_list_bind_uniform_set(computeList, uniformSetArray[i], i)
	rd.compute_list_dispatch(computeList, workGroup.x, workGroup.y, workGroup.z) #Work Groups
	rd.compute_list_end()

func getRIDStorageBufferInt(data : PackedInt32Array, rd : RenderingDevice) -> RID:
	var packedData := data.to_byte_array()
	var dataRID : RID = rd.storage_buffer_create(packedData.size(), packedData)
	return dataRID

func getUniformStorageBufferInt(dataRID : RID, binding : int) -> RDUniform:
	var storageBufferUniform := RDUniform.new()
	storageBufferUniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	storageBufferUniform.binding = binding
	storageBufferUniform.add_id(dataRID)
	return storageBufferUniform

func getRIDImage(image : Image, rd : RenderingDevice) -> RID:
	var imageSize := image.get_size()
	var textureView := RDTextureView.new()
	var textureFormat := RDTextureFormat.new()
	textureFormat.width = imageSize.x
	textureFormat.height = imageSize.y
	
	# Match the format to the image's actual format
	match image.get_format():
		Image.FORMAT_RGBA8:
			textureFormat.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
		Image.FORMAT_RGBAF:
			textureFormat.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
		Image.FORMAT_RF:
			textureFormat.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
		Image.FORMAT_RGF:
			textureFormat.format = RenderingDevice.DATA_FORMAT_R32G32_SFLOAT
		Image.FORMAT_RGBF:
			textureFormat.format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
		_:
			# Default to RGBA8
			print("WARNING: Unknown image format ", image.get_format(), ", defaulting to RGBA8")
			textureFormat.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
	
	textureFormat.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_STORAGE_BIT +
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT + 
		RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT + 
		RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	)
	var rid := rd.texture_create(textureFormat, textureView, [image.get_data()])
	return rid
