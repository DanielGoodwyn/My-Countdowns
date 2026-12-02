package com.danielgoodwyn.mycountdowns.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.graphics.asImageBitmap
import coil.compose.AsyncImage
import com.danielgoodwyn.mycountdowns.model.ResetItem
import com.danielgoodwyn.mycountdowns.model.UserProfile
import kotlinx.coroutines.delay
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
fun DashboardScreen(
    viewModel: CountdownsViewModel,
    onLoginClick: () -> Unit
) {
    val profiles by viewModel.profiles.collectAsState()
    val hiddenProfileUids by viewModel.hiddenProfileUids.collectAsState()
    val items by viewModel.items.collectAsState()
    val sortOption by viewModel.sortOption.collectAsState()
    val swatches by viewModel.swatches.collectAsState()

    var editingItem by remember { mutableStateOf<ResetItem?>(null) }
    var isCreatingNew by remember { mutableStateOf(false) }

    var isSearchOpen by remember { mutableStateOf(false) }
    var searchQuery by remember { mutableStateOf("") }
    var selectedTagFilters by remember { mutableStateOf<Set<String>>(emptySet()) }
    var tagBeingEdited by remember { mutableStateOf<String?>(null) }

    val handleRenameTag: (String, String) -> Unit = { oldTag, newTag ->
        val trimmed = newTag.trim()
        if (trimmed.isNotEmpty() && trimmed != oldTag) {
            viewModel.renameTag(oldTag, trimmed)
            if (selectedTagFilters.contains(oldTag)) {
                selectedTagFilters = (selectedTagFilters - oldTag) + trimmed
            }
        }
    }

    if (tagBeingEdited != null) {
        val oldTag = tagBeingEdited!!
        RenameTagDialog(
            oldTag = oldTag,
            onDismiss = { tagBeingEdited = null },
            onSave = { newTag ->
                handleRenameTag(oldTag, newTag)
                tagBeingEdited = null
            }
        )
    }

    val allExistingTags = remember(items) {
        items.flatMap { it.tags }
            .map { it.trim() }
            .filter { it.isNotEmpty() }
            .distinct()
            .sortedBy { it.lowercase() }
    }

    val visibleProfileItems = remember(items, profiles, hiddenProfileUids) {
        items.filter { item ->
            val profile = profiles.firstOrNull { it.appName == item.profileId }
            profile == null || !hiddenProfileUids.contains(profile.uid)
        }
    }

    val visibleTags = remember(visibleProfileItems, selectedTagFilters) {
        (visibleProfileItems.flatMap { it.tags } + selectedTagFilters)
            .map { it.trim() }
            .filter { it.isNotEmpty() }
            .distinct()
            .sortedBy { it.lowercase() }
    }

    if (editingItem != null || isCreatingNew) {
        EditCountdownDialog(
            item = editingItem,
            profiles = profiles,
            swatches = swatches,
            existingTags = allExistingTags,
            onDismiss = {
                editingItem = null
                isCreatingNew = false
            },
            onSave = { newItem ->
                viewModel.saveItem(newItem)
                editingItem = null
                isCreatingNew = false
            },
            onDelete = { itemToDelete ->
                viewModel.deleteItem(itemToDelete)
                editingItem = null
                isCreatingNew = false
            },
            onSaveSwatch = { viewModel.saveSwatch(it) },
            onDeleteSwatch = { viewModel.deleteSwatch(it) },
            onRenameTag = handleRenameTag
        )
    }

    var expandedProfileMenu by remember { mutableStateOf<String?>(null) }
    var profileToChangePhoto by remember { mutableStateOf<String?>(null) }
    
    val context = androidx.compose.ui.platform.LocalContext.current
    val photoLauncher = androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia()) { uri ->
        uri?.let {
            profileToChangePhoto?.let { appName ->
                try {
                    val bitmap = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.P) {
                        android.graphics.ImageDecoder.decodeBitmap(android.graphics.ImageDecoder.createSource(context.contentResolver, it))
                    } else {
                        android.provider.MediaStore.Images.Media.getBitmap(context.contentResolver, it)
                    }
                    val scaled = android.graphics.Bitmap.createScaledBitmap(bitmap, 200, 200, true)
                    val outputStream = java.io.ByteArrayOutputStream()
                    scaled.compress(android.graphics.Bitmap.CompressFormat.JPEG, 80, outputStream)
                    val base64 = android.util.Base64.encodeToString(outputStream.toByteArray(), android.util.Base64.NO_WRAP)
                    
                    viewModel.updateProfilePhoto(base64, appName)
                } catch (e: Exception) {
                    e.printStackTrace()
                }
            }
        }
        profileToChangePhoto = null
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("My Countdowns", fontWeight = FontWeight.Bold) },
                actions = {
                    profiles.forEach { profile ->
                        val isHidden = hiddenProfileUids.contains(profile.uid)
                        Box {
                            ProfileAvatar(
                                profile = profile,
                                isHidden = isHidden,
                                onClick = { expandedProfileMenu = profile.appName },
                                onLongClick = { viewModel.toggleProfileVisibility(profile.uid) }
                            )
                            DropdownMenu(
                                expanded = expandedProfileMenu == profile.appName,
                                onDismissRequest = { expandedProfileMenu = null }
                            ) {
                                DropdownMenuItem(
                                    text = {
                                        Text(
                                            text = profile.email,
                                            style = MaterialTheme.typography.labelSmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant
                                        )
                                    },
                                    enabled = false,
                                    onClick = {}
                                )
                                DropdownMenuItem(
                                    text = { Text(if (isHidden) "Show Countdowns" else "Hide Countdowns") },
                                    onClick = {
                                        viewModel.toggleProfileVisibility(profile.uid)
                                        expandedProfileMenu = null
                                    }
                                )
                                DropdownMenuItem(
                                    text = { Text("Change Photo") },
                                    onClick = {
                                        profileToChangePhoto = profile.appName
                                        expandedProfileMenu = null
                                        photoLauncher.launch(androidx.activity.result.PickVisualMediaRequest(androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia.ImageOnly))
                                    }
                                )
                                DropdownMenuItem(
                                    text = { Text("Log Out") },
                                    onClick = {
                                        viewModel.logout(profile.appName)
                                        expandedProfileMenu = null
                                    }
                                )
                            }
                        }
                    }
                    IconButton(onClick = {
                        isSearchOpen = !isSearchOpen
                        if (!isSearchOpen) searchQuery = ""
                    }) {
                        Icon(
                            Icons.Default.Search,
                            contentDescription = "Search Countdowns",
                            tint = if (isSearchOpen || searchQuery.isNotBlank()) MaterialTheme.colorScheme.primary else LocalContentColor.current
                        )
                    }
                    IconButton(onClick = onLoginClick) {
                        Icon(Icons.Default.Add, contentDescription = "Add Account")
                    }
                }
            )
        },
        floatingActionButton = {
            FloatingActionButton(onClick = { isCreatingNew = true }) {
                Icon(Icons.Default.Add, contentDescription = "Add Item")
            }
        }
    ) { padding ->
        val filteredItems = remember(visibleProfileItems, selectedTagFilters, searchQuery) {
            var list = visibleProfileItems
            if (selectedTagFilters.isNotEmpty()) {
                list = list.filter { item ->
                    item.tags.any { selectedTagFilters.contains(it) }
                }
            }
            val q = searchQuery.trim().lowercase()
            if (q.isNotEmpty()) {
                list = list.filter { item ->
                    item.name.lowercase().contains(q) ||
                    (item.url?.lowercase()?.contains(q) == true) ||
                    item.tags.any { it.lowercase().contains(q) }
                }
            }
            list
        }

        val sortedItems = when (sortOption) {
            "Soonest First" -> filteredItems.sortedBy { it.resetTime }
            "Latest First" -> filteredItems.sortedByDescending { it.resetTime }
            "Alphabetical" -> filteredItems.sortedBy { it.name.lowercase() }
            "Custom Order" -> filteredItems.sortedBy { it.orderIndex }
            else -> filteredItems
        }
        
        LaunchedEffect(sortedItems.size) {
            android.util.Log.d("DashboardScreen", "Rendering ${sortedItems.size} items, profiles size: ${profiles.size}")
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
        ) {
            if (isSearchOpen) {
                OutlinedTextField(
                    value = searchQuery,
                    onValueChange = { searchQuery = it },
                    placeholder = { Text("Search by name, tag, or link...") },
                    leadingIcon = { Icon(Icons.Default.Search, contentDescription = null) },
                    trailingIcon = {
                        IconButton(onClick = {
                            if (searchQuery.isNotEmpty()) {
                                searchQuery = ""
                            } else {
                                isSearchOpen = false
                            }
                        }) {
                            Icon(Icons.Default.Close, contentDescription = "Clear Search")
                        }
                    },
                    singleLine = true,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 12.dp, vertical = 6.dp)
                )
            }

            ScrollableTabRow(
                selectedTabIndex = listOf("Soonest First", "Latest First", "Alphabetical", "Custom Order").indexOf(sortOption).coerceAtLeast(0),
                edgePadding = 8.dp,
                modifier = Modifier.fillMaxWidth()
            ) {
                listOf("Soonest First", "Latest First", "Alphabetical", "Custom Order").forEach { title ->
                    Tab(
                        selected = sortOption == title,
                        onClick = { viewModel.updateSortOption(title) },
                        text = { Text(title) }
                    )
                }
            }

            // Tag Filter Row near Sort Options
            if (profiles.isNotEmpty()) {
                LazyRow(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 12.dp, vertical = 4.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    item {
                        FilterChip(
                            selected = selectedTagFilters.isEmpty(),
                            onClick = { selectedTagFilters = emptySet() },
                            label = { Text("All", fontSize = 12.sp) }
                        )
                    }
                    if (visibleTags.isEmpty()) {
                        item {
                            Text(
                                text = "No tags yet",
                                fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.padding(start = 4.dp)
                            )
                        }
                    } else {
                        items(visibleTags) { tag ->
                            val isSelected = selectedTagFilters.contains(tag)
                            Surface(
                                shape = RoundedCornerShape(8.dp),
                                color = if (isSelected) MaterialTheme.colorScheme.secondaryContainer else Color.Transparent,
                                contentColor = if (isSelected) MaterialTheme.colorScheme.onSecondaryContainer else MaterialTheme.colorScheme.onSurfaceVariant,
                                border = if (isSelected) null else androidx.compose.foundation.BorderStroke(1.dp, MaterialTheme.colorScheme.outline),
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .combinedClickable(
                                        onClick = {
                                            selectedTagFilters = if (isSelected) {
                                                selectedTagFilters - tag
                                            } else {
                                                selectedTagFilters + tag
                                            }
                                        },
                                        onLongClick = { tagBeingEdited = tag }
                                    )
                            ) {
                                Text(
                                    text = tag,
                                    fontSize = 12.sp,
                                    fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 7.dp)
                                )
                            }
                        }
                    }
                }
            }

            if (profiles.isEmpty()) {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text("Welcome to My Countdowns!", style = MaterialTheme.typography.titleLarge)
                        Spacer(modifier = Modifier.height(16.dp))
                        Button(onClick = onLoginClick) {
                            Text("Sign In with Google")
                        }
                    }
                }
            } else if (sortedItems.isEmpty() && items.isNotEmpty()) {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(
                            "No countdowns match your current filters.",
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                        if (searchQuery.isNotBlank() || selectedTagFilters.isNotEmpty()) {
                            Spacer(modifier = Modifier.height(8.dp))
                            TextButton(onClick = {
                                searchQuery = ""
                                selectedTagFilters = emptySet()
                            }) {
                                Text("Clear Search & Tag Filters")
                            }
                        }
                    }
                }
            } else {
                val isCustomOrder = sortOption == "Custom Order"
                androidx.compose.foundation.lazy.LazyColumn(
                    modifier = Modifier.fillMaxSize()
                ) {
                    items(sortedItems.size, key = { sortedItems[it].id }) { index ->
                        CountdownRow(
                            item = sortedItems[index],
                            isCustomOrder = isCustomOrder,
                            onMoveUp = if (isCustomOrder && index > 0) { { viewModel.moveItem(index, index - 1, sortedItems) } } else null,
                            onMoveDown = if (isCustomOrder && index < sortedItems.size - 1) { { viewModel.moveItem(index, index + 1, sortedItems) } } else null,
                            onDelete = { viewModel.deleteItem(sortedItems[index]) },
                            onEditTag = { tag -> tagBeingEdited = tag },
                            onClick = { editingItem = sortedItems[index] }
                        )
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ProfileAvatar(
    profile: UserProfile,
    isHidden: Boolean = false,
    onClick: () -> Unit,
    onLongClick: (() -> Unit)? = null
) {
    val defaultRingColor = MaterialTheme.colorScheme.outline
    val ringColor = try {
        val hex = profile.ringColor
        if (!hex.isNullOrBlank()) {
            Color(android.graphics.Color.parseColor(if (hex.startsWith("#")) hex else "#$hex"))
        } else {
            defaultRingColor
        }
    } catch (e: Exception) {
        defaultRingColor
    }
    
    Box(
        modifier = Modifier
            .padding(4.dp)
            .size(40.dp)
            .alpha(if (isHidden) 0.5f else 1f)
            .clip(CircleShape)
            .border(2.dp, ringColor, CircleShape)
            .combinedClickable(
                onClick = { onClick() },
                onLongClick = { onLongClick?.invoke() }
            ),
        contentAlignment = Alignment.Center
    ) {
        val customBitmap = remember(profile.customPhotoBase64) {
            profile.customPhotoBase64?.let { decodeBase64ToImageBitmap(it) }
        }
        
        if (customBitmap != null) {
            androidx.compose.foundation.Image(
                bitmap = customBitmap,
                contentDescription = "Profile Photo",
                modifier = Modifier
                    .size(36.dp)
                    .clip(CircleShape),
                contentScale = androidx.compose.ui.layout.ContentScale.Crop
            )
        } else if (profile.photoUrl != null) {
            AsyncImage(
                model = profile.photoUrl,
                contentDescription = "Profile Photo",
                modifier = Modifier
                    .size(36.dp)
                    .clip(CircleShape),
                contentScale = androidx.compose.ui.layout.ContentScale.Crop
            )
        } else {
            Icon(Icons.Default.Person, contentDescription = "Profile", modifier = Modifier.size(24.dp))
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun CountdownRow(
    item: ResetItem,
    isCustomOrder: Boolean = false,
    onMoveUp: (() -> Unit)? = null,
    onMoveDown: (() -> Unit)? = null,
    onDelete: (() -> Unit)? = null,
    onEditTag: ((String) -> Unit)? = null,
    onClick: () -> Unit
) {
    val context = LocalContext.current
    var timeLeft by remember { mutableStateOf(calculateTimeLeft(item.resetTime)) }
    
    LaunchedEffect(item.resetTime) {
        while (true) {
            timeLeft = calculateTimeLeft(item.resetTime)
            delay(1000)
        }
    }
    
    val hexString = if (item.hexColor.startsWith("#")) item.hexColor else "#${item.hexColor}"
    val bgColor = try {
        Color(android.graphics.Color.parseColor(hexString))
    } catch (e: Exception) {
        Color.DarkGray
    }

    val handleCircleClick = {
        if (!item.url.isNullOrBlank()) {
            var target = item.url!!.trim()
            if (!target.startsWith("http://", ignoreCase = true) && !target.startsWith("https://", ignoreCase = true)) {
                target = "https://$target"
            }
            try {
                val intent = android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(target))
                context.startActivity(intent)
            } catch (e: Exception) {
                e.printStackTrace()
                onClick()
            }
        } else {
            onClick()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(bgColor.copy(alpha = 0.2f))
            .clickable { onClick() }
    ) {
        Box(modifier = Modifier.fillMaxWidth().height(4.dp).background(bgColor))
        
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            val bgBitmap = remember(item.imageDataBase64) {
                item.imageDataBase64?.let { decodeBase64ToImageBitmap(it) }
            }
            if (bgBitmap != null) {
                androidx.compose.foundation.Image(
                    bitmap = bgBitmap,
                    contentDescription = "Background",
                    modifier = Modifier
                        .size(50.dp)
                        .clip(CircleShape)
                        .background(Color.White)
                        .border(2.dp, bgColor, CircleShape)
                        .clickable { handleCircleClick() },
                    contentScale = androidx.compose.ui.layout.ContentScale.Crop
                )
            } else {
                Box(
                    modifier = Modifier
                        .size(50.dp)
                        .clip(CircleShape)
                        .background(bgColor)
                        .border(2.dp, bgColor, CircleShape)
                        .clickable { handleCircleClick() },
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = item.name.take(1).uppercase(),
                        color = Color.White,
                        fontSize = 24.sp,
                        fontWeight = FontWeight.Bold
                    )
                }
            }
            
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = item.name,
                    fontWeight = FontWeight.Bold,
                    fontSize = 18.sp,
                    maxLines = 1,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis
                )
                
                val dateFormat = remember { java.text.SimpleDateFormat("MMM d, yyyy 'at' h:mm a", java.util.Locale.getDefault()) }
                Text(
                    text = dateFormat.format(java.util.Date(item.resetTime)),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp
                )
                
                Text(
                    text = timeLeft,
                    fontWeight = FontWeight.Medium,
                    fontSize = 14.sp,
                    color = if (item.resetTime > System.currentTimeMillis()) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.error
                )

                if (item.tags.isNotEmpty()) {
                    LazyRow(
                        modifier = Modifier.padding(top = 4.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        items(item.tags) { tag ->
                            Text(
                                text = tag,
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Medium,
                                color = MaterialTheme.colorScheme.onSurface,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(50))
                                    .background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.12f))
                                    .combinedClickable(
                                        onClick = { onClick() },
                                        onLongClick = { onEditTag?.invoke(tag) }
                                    )
                                    .padding(horizontal = 8.dp, vertical = 2.dp)
                            )
                        }
                    }
                }
            }

            if (isCustomOrder) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    IconButton(onClick = { onMoveUp?.invoke() }, enabled = onMoveUp != null, modifier = Modifier.size(32.dp)) {
                        Icon(androidx.compose.material.icons.Icons.Default.KeyboardArrowUp, contentDescription = "Move Up")
                    }
                    IconButton(onClick = { onMoveDown?.invoke() }, enabled = onMoveDown != null, modifier = Modifier.size(32.dp)) {
                        Icon(androidx.compose.material.icons.Icons.Default.KeyboardArrowDown, contentDescription = "Move Down")
                    }
                }
            }

            if (onDelete != null) {
                IconButton(onClick = onDelete) {
                    Icon(
                        Icons.Default.Delete,
                        contentDescription = "Delete Countdown",
                        tint = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
        }
        
        Box(modifier = Modifier.fillMaxWidth().height(4.dp).background(bgColor))
    }
}

@Composable
fun RenameTagDialog(
    oldTag: String,
    onDismiss: () -> Unit,
    onSave: (String) -> Unit
) {
    var editedTag by remember(oldTag) { mutableStateOf(oldTag) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("Edit Tag")
                IconButton(onClick = onDismiss, modifier = Modifier.size(32.dp)) {
                    Icon(Icons.Default.Close, contentDescription = "Cancel")
                }
            }
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = editedTag,
                    onValueChange = { editedTag = it },
                    label = { Text("Tag name") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Text(
                    text = "Updates all countdowns tagged \"$oldTag\".",
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Icon(Icons.Default.Close, contentDescription = null, modifier = Modifier.size(16.dp))
                Spacer(modifier = Modifier.width(4.dp))
                Text("Cancel")
            }
        },
        confirmButton = {
            Button(
                onClick = { onSave(editedTag) },
                enabled = editedTag.isNotBlank()
            ) {
                Text("💾 Save")
            }
        }
    )
}

fun decodeBase64ToImageBitmap(base64Str: String): androidx.compose.ui.graphics.ImageBitmap? {
    return try {
        val imageBytes = android.util.Base64.decode(base64Str, android.util.Base64.DEFAULT)
        val bitmap = android.graphics.BitmapFactory.decodeByteArray(imageBytes, 0, imageBytes.size)
        bitmap.asImageBitmap()
    } catch (e: Exception) {
        null
    }
}

fun calculateTimeLeft(resetTimeMs: Long): String {
    val now = System.currentTimeMillis()
    if (now >= resetTimeMs) return "Countdown complete!"
    
    val diff = resetTimeMs - now + 59999
    val days = diff / (1000 * 60 * 60 * 24)
    val hours = (diff / (1000 * 60 * 60)) % 24
    val mins = (diff / (1000 * 60)) % 60
    
    val parts = mutableListOf<String>()
    if (days > 0) parts.add("${days}d")
    if (hours > 0) parts.add("${hours}h")
    if (mins >= 0) parts.add("${mins}m")
    
    return parts.joinToString(" ") + " left"
}
