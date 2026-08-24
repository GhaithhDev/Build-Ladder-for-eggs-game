local ModelUtils = {}

function ModelUtils.GetModelBottom(model: Model)
	local boundingCFrame, boundingSize = model:GetBoundingBox()
	local bottomY = boundingCFrame.Position.Y - boundingSize.Y / 2
	return bottomY
end

function ModelUtils.AlignModelBottom(model: Model, targetPosition: Vector3)
	local boundingCFrame , _ = model:GetBoundingBox()
	local bottomY = ModelUtils.GetModelBottom(model)

	local delta = Vector3.new(
		targetPosition.X - boundingCFrame.Position.X,
		targetPosition.Y - bottomY,
		targetPosition.Z - boundingCFrame.Position.Z
	)
	model:PivotTo(model:GetPivot() + delta)
end

function ModelUtils.AlignModelCenter(model: Model, targetPosition: Vector3)
	local boundingCFrame = model:GetBoundingBox()
	local delta = targetPosition - boundingCFrame.Position
	model:PivotTo(model:GetPivot() + delta)
end

-- Shape-agnostic "how big does this bounding box read overall" - cube root of its
-- volume. Unlike a footprint radius (max(X,Z)/2), this isn't skewed by aspect ratio,
-- so it's the right metric for scaling one model to visually match another
-- differently-shaped model's size (see AnimalsService.ComputeAnimalScale).
function ModelUtils.GetOverallSize(size: Vector3): number
	return (size.X * size.Y * size.Z) ^ (1 / 3)
end

return ModelUtils
