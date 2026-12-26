/// A folder held open by its descriptor ([FolderHeldOpen]), and files and
/// folders opened, made, renamed and removed by name inside it. A path
/// opened beneath it is resolved by the kernel, which follows links but
/// refuses any step above the folder; a name opened here is never followed
/// through a link. Because the folder is held open, a folder removed and
/// remade under the same path meanwhile is not the one these calls reach.
///
/// Opened to read ([OpenFolder.at]) it is an [OpenFolder], which can also set
/// the folder's own mode and group; opened to step through only
/// ([FolderHeldOpen.passThrough]) it needs just search permission on the
/// folder and cannot.
library;

export 'src/folder_held_open.dart';
